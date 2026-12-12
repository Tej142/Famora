import hmac
import re
import secrets

from flask import Blueprint, current_app, g, jsonify, make_response, request
from sqlalchemy.exc import IntegrityError

from ...email_service import (
    send_password_reset_email,
    send_signin_code_email,
    send_signup_otp_email,
)
from ...errors import ApiError
from ...extensions import db, limiter
from ...models import EmailChallenge, FAMILY_ROLES, Family, RefreshToken, User, utc_now
from ...security import (
    clear_auth_cookies,
    create_access_token,
    ensure_utc,
    hash_password,
    hash_token,
    issue_refresh_token,
    require_auth,
    revoke_all_user_refresh_tokens,
    set_auth_cookies,
    verify_cookie_request_origin,
    verify_password,
)
from ...serializers import serialize_user
from ...utils import get_json_body, record_activity

auth_bp = Blueprint("auth", __name__, url_prefix="/auth")

EMAIL_RE = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]+$")
MAX_OTP_ATTEMPTS = 5


def _build_auth_response(user: User, raw_refresh: str, status_code: int):
    access_token = create_access_token(user)
    response = make_response(
        jsonify(
            {
                "user": serialize_user(user, include_family_name=True),
                "access_token": access_token,
                "refresh_token": raw_refresh,
            }
        ),
        status_code,
    )
    set_auth_cookies(
        response,
        access_token=access_token,
        refresh_token=raw_refresh,
    )
    return response


def _get_family_user_by_email(email: str) -> User | None:
    return User.query.filter(
        User.email == email,
        User.access_level != "super_admin",
    ).first()


def _get_primary_email_challenge_user(email: str) -> User | None:
    family_user = _get_family_user_by_email(email)
    if family_user is not None:
        return family_user
    return User.query.filter_by(email=email, access_level="super_admin").first()


def _ensure_no_sibling_password_collision(
    *, email: str, password: str, exclude_user_id: int | None = None
) -> None:
    query = User.query.filter(User.email == email)
    if exclude_user_id is not None:
        query = query.filter(User.id != exclude_user_id)
    for other in query.all():
        if verify_password(password, other.password_hash):
            raise ApiError(
                "validation_error",
                "Choose a password different from your other account password for this email.",
                400,
            )


def _validate_signup_input(data: dict) -> tuple[str, str, str, Family, str]:
    name = str(data.get("name", "")).strip()
    email = str(data.get("email", "")).strip().lower()
    password = str(data.get("password", ""))
    raw_code = str(data.get("family_code", "")).strip().upper()
    role_label = str(data.get("role", data.get("role_label", ""))).strip()

    if not name or len(name) > 100:
        raise ApiError(
            "validation_error", "Name must be between 1 and 100 characters.", 400
        )
    if not email or len(email) > 255 or not EMAIL_RE.match(email):
        raise ApiError("validation_error", "A valid email address is required.", 400)
    if len(password) < 8:
        raise ApiError(
            "validation_error",
            "Password must be at least 8 characters long.",
            400,
        )
    if role_label not in FAMILY_ROLES:
        raise ApiError(
            "validation_error",
            f"Role must be one of: {', '.join(FAMILY_ROLES)}.",
            400,
        )
    if not raw_code:
        raise ApiError("validation_error", "Family code is required.", 400)

    family = Family.query.filter_by(code=raw_code).first()
    if family is None:
        raise ApiError("invalid_family_code", "Family code was not found.", 404)
    if not family.is_active:
        raise ApiError(
            "family_code_inactive",
            "This family code has been deactivated and no longer accepts new sign-ups.",
            403,
        )

    if _get_family_user_by_email(email) is not None:
        raise ApiError(
            "email_already_exists",
            "An account with this email already exists.",
            409,
        )

    _ensure_no_sibling_password_collision(email=email, password=password)

    return name, email, password, family, role_label


def _create_family_user(
    *,
    family: Family,
    name: str,
    email: str,
    password_hash: str,
    role_label: str,
    email_verified: bool,
) -> tuple[User, str]:
    is_first_member = User.query.filter_by(family_id=family.id).count() == 0
    now = utc_now()

    user = User(
        family_id=family.id,
        name=name,
        email=email,
        password_hash=password_hash,
        role_label=role_label,
        access_level="family_head" if is_first_member else "member",
        can_clear=False,
        email_verified=email_verified,
        status="active" if is_first_member else "pending",
        joined_at=now if is_first_member else None,
    )

    db.session.add(user)
    db.session.flush()

    if user.status == "pending":
        record_activity(
            family_id=family.id,
            actor_id=user.id,
            target_user_id=user.id,
            action="join_requested",
            summary=f"{user.name} requested to join as {user.role_label}",
            details={
                "user_name": user.name,
                "role_label": user.role_label,
            },
        )

    raw_refresh, _ = issue_refresh_token(user)
    return user, raw_refresh


def _invalidate_open_challenges(*, email: str, purpose: str) -> None:
    now = utc_now()
    EmailChallenge.query.filter(
        EmailChallenge.email == email,
        EmailChallenge.purpose == purpose,
        EmailChallenge.used_at.is_(None),
    ).update({"used_at": now}, synchronize_session=False)


def _verify_email_otp(
    *, email: str, purpose: str, raw_code: str, error_code: str
) -> EmailChallenge:
    challenge = (
        EmailChallenge.query.filter(
            EmailChallenge.email == email,
            EmailChallenge.purpose == purpose,
            EmailChallenge.used_at.is_(None),
        )
        .order_by(EmailChallenge.created_at.desc(), EmailChallenge.id.desc())
        .first()
    )
    if challenge is None:
        raise ApiError(
            error_code,
            "No active verification code found. Please request a new code.",
            400,
        )

    now = utc_now()
    expires_at = ensure_utc(challenge.expires_at)
    if expires_at is None or expires_at <= now:
        challenge.used_at = now
        db.session.commit()
        raise ApiError(
            "code_expired",
            "Verification code has expired. Please request a new one.",
            400,
        )

    if challenge.attempts >= MAX_OTP_ATTEMPTS:
        challenge.used_at = now
        db.session.commit()
        raise ApiError(
            "too_many_attempts",
            "Too many incorrect attempts. Please request a new code.",
            429,
        )

    if not hmac.compare_digest(challenge.code_hash, hash_token(raw_code)):
        challenge.attempts += 1
        db.session.commit()
        raise ApiError(error_code, "Incorrect verification code.", 400)

    return challenge


@auth_bp.post("/signup/request-otp")
@limiter.limit("10 per minute")
def request_signup_otp():
    data = get_json_body()
    name, email, password, family, role_label = _validate_signup_input(data)

    _invalidate_open_challenges(email=email, purpose="signup_otp")

    otp = f"{secrets.randbelow(1_000_000):06d}"
    now = utc_now()
    challenge = EmailChallenge(
        email=email,
        purpose="signup_otp",
        code_hash=hash_token(otp),
        payload_json={
            "name": name,
            "password_hash": hash_password(password),
            "family_id": family.id,
            "role_label": role_label,
        },
        expires_at=now + current_app.config["EMAIL_OTP_EXPIRES"],
    )
    db.session.add(challenge)
    db.session.flush()

    try:
        send_signup_otp_email(to_email=email, name=name, otp=otp)
    except ApiError:
        db.session.rollback()
        raise

    db.session.commit()
    return {"message": "Verification code sent to your email."}, 200


@auth_bp.post("/signup/verify-otp")
@limiter.limit("10 per minute")
def verify_signup_otp():
    data = get_json_body()
    email = str(data.get("email", "")).strip().lower()
    otp = str(data.get("otp", "")).strip()

    if not email or not EMAIL_RE.match(email):
        raise ApiError("validation_error", "A valid email address is required.", 400)
    if not otp or len(otp) != 6 or not otp.isdigit():
        raise ApiError("validation_error", "Enter the 6-digit verification code.", 400)

    challenge = _verify_email_otp(
        email=email,
        purpose="signup_otp",
        raw_code=otp,
        error_code="invalid_otp",
    )

    payload = challenge.payload_json or {}
    family = db.session.get(Family, payload.get("family_id"))
    if family is None or not family.is_active:
        raise ApiError(
            "family_code_inactive",
            "This family code is no longer active.",
            403,
        )

    if _get_family_user_by_email(email) is not None:
        raise ApiError(
            "email_already_exists",
            "An account with this email already exists.",
            409,
        )

    try:
        challenge.used_at = utc_now()
        user, raw_refresh = _create_family_user(
            family=family,
            name=str(payload["name"]),
            email=email,
            password_hash=str(payload["password_hash"]),
            role_label=str(payload["role_label"]),
            email_verified=True,
        )
        db.session.commit()
    except IntegrityError as exc:
        db.session.rollback()
        raise ApiError(
            "email_already_exists",
            "An account with this email already exists.",
            409,
        ) from exc

    return _build_auth_response(user, raw_refresh, 201)


@auth_bp.post("/signup")
@limiter.limit("10 per minute")
def signup():
    data = get_json_body()
    name, email, password, family, role_label = _validate_signup_input(data)

    try:
        user, raw_refresh = _create_family_user(
            family=family,
            name=name,
            email=email,
            password_hash=hash_password(password),
            role_label=role_label,
            email_verified=True,
        )
        db.session.commit()
    except IntegrityError as exc:
        db.session.rollback()
        raise ApiError(
            "email_already_exists",
            "An account with this email already exists.",
            409,
        ) from exc

    return _build_auth_response(user, raw_refresh, 201)


@auth_bp.post("/login")
@limiter.limit("10 per minute")
def login():
    data = get_json_body()
    email = str(data.get("email", "")).strip().lower()
    password = str(data.get("password", ""))

    if not email or not password:
        raise ApiError("validation_error", "Email and password are required.", 400)

    candidates = User.query.filter_by(email=email).all()
    user = next(
        (u for u in candidates if verify_password(password, u.password_hash)),
        None,
    )
    if user is None:
        raise ApiError("invalid_credentials", "Invalid email or password.", 401)

    if user.status in ("rejected", "removed", "suspended"):
        raise ApiError(
            "account_inactive",
            f"Your account is {user.status} and cannot sign in.",
            403,
        )

    raw_refresh, _ = issue_refresh_token(user)
    db.session.commit()

    return _build_auth_response(user, raw_refresh, 200)


@auth_bp.post("/signin-code/request")
@limiter.limit("10 per minute")
def request_signin_code():
    data = get_json_body()
    email = str(data.get("email", "")).strip().lower()
    if not email or not EMAIL_RE.match(email):
        raise ApiError("validation_error", "A valid email address is required.", 400)

    user = _get_primary_email_challenge_user(email)
    if user is not None and user.status in ("active", "pending"):
        _invalidate_open_challenges(email=email, purpose="signin_code")
        code = f"{secrets.randbelow(1_000_000):06d}"
        now = utc_now()
        challenge = EmailChallenge(
            user_id=user.id,
            email=email,
            purpose="signin_code",
            code_hash=hash_token(code),
            expires_at=now + current_app.config["SIGNIN_CODE_EXPIRES"],
        )
        db.session.add(challenge)
        db.session.flush()
        try:
            send_signin_code_email(to_email=email, name=user.name, code=code)
        except ApiError:
            db.session.rollback()
            raise
        db.session.commit()

    return {
        "message": "If an account exists for this email, a sign-in code has been sent."
    }, 200


@auth_bp.post("/signin-code/verify")
@limiter.limit("10 per minute")
def verify_signin_code():
    data = get_json_body()
    email = str(data.get("email", "")).strip().lower()
    code = str(data.get("code", "")).strip()

    if not email or not EMAIL_RE.match(email):
        raise ApiError("validation_error", "A valid email address is required.", 400)
    if not code or len(code) != 6 or not code.isdigit():
        raise ApiError("validation_error", "Enter the 6-digit sign-in code.", 400)

    challenge = _verify_email_otp(
        email=email,
        purpose="signin_code",
        raw_code=code,
        error_code="invalid_signin_code",
    )

    user = db.session.get(User, challenge.user_id) if challenge.user_id else None
    if user is None:
        raise ApiError("invalid_signin_code", "Account not found.", 401)
    if user.status in ("rejected", "removed", "suspended"):
        raise ApiError(
            "account_inactive",
            f"Your account is {user.status} and cannot sign in.",
            403,
        )

    challenge.used_at = utc_now()
    user.email_verified = True
    raw_refresh, _ = issue_refresh_token(user)
    db.session.commit()

    return _build_auth_response(user, raw_refresh, 200)


@auth_bp.post("/password-reset/request")
@limiter.limit("5 per minute")
def request_password_reset():
    data = get_json_body()
    email = str(data.get("email", "")).strip().lower()
    if not email or not EMAIL_RE.match(email):
        raise ApiError("validation_error", "A valid email address is required.", 400)

    user = _get_primary_email_challenge_user(email)
    if user is not None and user.status in ("active", "pending"):
        _invalidate_open_challenges(email=email, purpose="password_reset")
        raw_token = secrets.token_urlsafe(32)
        now = utc_now()
        challenge = EmailChallenge(
            user_id=user.id,
            email=email,
            purpose="password_reset",
            code_hash=hash_token(raw_token),
            expires_at=now + current_app.config["PASSWORD_RESET_EXPIRES"],
        )
        db.session.add(challenge)
        db.session.flush()

        base_url = current_app.config["APP_PUBLIC_URL"].rstrip("/")
        reset_url = f"{base_url}/reset-password?token={raw_token}"
        try:
            send_password_reset_email(
                to_email=email,
                name=user.name,
                reset_url=reset_url,
                raw_token=raw_token,
            )
        except ApiError:
            db.session.rollback()
            raise
        db.session.commit()

    return {
        "message": "If an account exists for this email, a password reset link has been sent."
    }, 200


@auth_bp.post("/password-reset/confirm")
@limiter.limit("10 per minute")
def confirm_password_reset():
    data = get_json_body()
    raw_token = str(data.get("token", "")).strip()
    new_password = str(data.get("new_password", ""))

    if not raw_token:
        raise ApiError("validation_error", "Reset token is required.", 400)
    if len(new_password) < 8:
        raise ApiError(
            "validation_error",
            "New password must be at least 8 characters long.",
            400,
        )

    challenge = EmailChallenge.query.filter(
        EmailChallenge.purpose == "password_reset",
        EmailChallenge.code_hash == hash_token(raw_token),
        EmailChallenge.used_at.is_(None),
    ).first()
    if challenge is None:
        raise ApiError(
            "invalid_reset_token",
            "This password reset link is invalid or has already been used.",
            400,
        )

    now = utc_now()
    expires_at = ensure_utc(challenge.expires_at)
    if expires_at is None or expires_at <= now:
        challenge.used_at = now
        db.session.commit()
        raise ApiError(
            "reset_token_expired",
            "This password reset link has expired. Please request a new one.",
            400,
        )

    user = db.session.get(User, challenge.user_id) if challenge.user_id else None
    if user is None or user.status in ("rejected", "removed", "suspended"):
        raise ApiError("account_inactive", "Account cannot reset password.", 403)

    _ensure_no_sibling_password_collision(
        email=user.email,
        password=new_password,
        exclude_user_id=user.id,
    )
    user.password_hash = hash_password(new_password)
    user.email_verified = True
    challenge.used_at = now
    revoke_all_user_refresh_tokens(user.id)
    db.session.commit()

    return {
        "ok": True,
        "message": "Your password has been reset. You can now sign in.",
    }, 200


@auth_bp.post("/refresh")
def refresh():
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        raise ApiError("invalid_json", "Request body must be a JSON object.", 400)

    body_token = str(data.get("refresh_token", "")).strip()
    cookie_token = request.cookies.get(
        current_app.config["AUTH_REFRESH_COOKIE_NAME"], ""
    ).strip()
    via_cookie = not body_token and bool(cookie_token)
    if via_cookie:
        verify_cookie_request_origin()

    raw_token = body_token or cookie_token
    if not raw_token:
        raise ApiError("validation_error", "refresh_token is required.", 400)

    token_row = RefreshToken.query.filter_by(token_hash=hash_token(raw_token)).first()
    if token_row is None:
        raise ApiError("invalid_refresh_token", "Invalid refresh token.", 401)

    now = utc_now()
    if token_row.revoked_at is not None:
        revoke_all_user_refresh_tokens(token_row.user_id)
        db.session.commit()
        raise ApiError(
            "refresh_token_reused",
            "Refresh token has already been used. Please sign in again.",
            401,
        )

    expires_at = ensure_utc(token_row.expires_at)
    if expires_at is None or expires_at <= now:
        raise ApiError("refresh_token_expired", "Refresh token has expired.", 401)

    user = token_row.user
    if user is None or user.status in ("rejected", "removed", "suspended"):
        revoke_all_user_refresh_tokens(token_row.user_id)
        db.session.commit()
        raise ApiError("account_inactive", "Account cannot access the system.", 403)

    new_raw, new_row = issue_refresh_token(user)
    token_row.revoked_at = now
    token_row.replaced_by_id = new_row.id
    db.session.commit()

    return _build_auth_response(user, new_raw, 200)


@auth_bp.post("/logout")
def logout():
    data = request.get_json(silent=True) or {}
    if not isinstance(data, dict):
        raise ApiError("invalid_json", "Request body must be a JSON object.", 400)

    body_token = str(data.get("refresh_token", "")).strip()
    cookie_token = request.cookies.get(
        current_app.config["AUTH_REFRESH_COOKIE_NAME"], ""
    ).strip()
    if not body_token and (
        cookie_token
        or request.cookies.get(current_app.config["AUTH_ACCESS_COOKIE_NAME"])
    ):
        verify_cookie_request_origin()

    raw_token = body_token or cookie_token
    if raw_token:
        token_row = RefreshToken.query.filter_by(
            token_hash=hash_token(raw_token)
        ).first()
        if token_row is not None and token_row.revoked_at is None:
            token_row.revoked_at = utc_now()
            db.session.commit()

    response = make_response(jsonify({"ok": True}), 200)
    clear_auth_cookies(response)
    return response


@auth_bp.get("/me")
@require_auth(allow_pending=True)
def me():
    return {"user": serialize_user(g.current_user, include_family_name=True)}, 200


@auth_bp.patch("/me")
@require_auth(allow_pending=True)
def update_me():
    user: User = g.current_user
    data = get_json_body()

    if "name" in data:
        name = str(data["name"]).strip()
        if not name or len(name) > 100:
            raise ApiError(
                "validation_error",
                "Name must be between 1 and 100 characters.",
                400,
            )
        user.name = name

    if "role" in data or "role_label" in data:
        role_label = str(data.get("role", data.get("role_label", ""))).strip()
        if user.access_level != "super_admin":
            if role_label not in FAMILY_ROLES:
                raise ApiError(
                    "validation_error",
                    f"Role must be one of: {', '.join(FAMILY_ROLES)}.",
                    400,
                )
            user.role_label = role_label

    if "new_password" in data and data["new_password"] is not None:
        current_pw = str(data.get("current_password", ""))
        new_pw = str(data.get("new_password", ""))
        if not verify_password(current_pw, user.password_hash):
            raise ApiError(
                "invalid_credentials",
                "Current password is incorrect.",
                401,
            )
        if len(new_pw) < 8:
            raise ApiError(
                "validation_error",
                "New password must be at least 8 characters long.",
                400,
            )
        _ensure_no_sibling_password_collision(
            email=user.email,
            password=new_pw,
            exclude_user_id=user.id,
        )
        user.password_hash = hash_password(new_pw)

    db.session.commit()
    return {"user": serialize_user(user, include_family_name=True)}, 200


@auth_bp.delete("/me")
@require_auth(allow_pending=True)
def delete_my_account():
    user: User = g.current_user
    if user.access_level == "super_admin":
        raise ApiError(
            "forbidden",
            "Super Admin account cannot be self-deleted via this endpoint.",
            403,
        )

    body = request.get_json(silent=True)
    if isinstance(body, dict) and "password" in body:
        if not verify_password(str(body.get("password", "")), user.password_hash):
            raise ApiError("invalid_credentials", "Incorrect password.", 401)

    user.name = "Deleted User"
    user.email = f"deleted-{user.id}-{secrets.token_hex(4)}@deleted.local"
    user.password_hash = "!"
    user.status = "removed"
    user.can_clear = False
    revoke_all_user_refresh_tokens(user.id)
    user.device_tokens.delete()
    db.session.commit()

    response = make_response(jsonify({"ok": True}), 200)
    clear_auth_cookies(response)
    return response
