import hashlib
import secrets
from datetime import datetime, timezone
from functools import wraps
from urllib.parse import urlparse

import bcrypt
import jwt
from flask import Response, current_app, g, request

from .errors import ApiError
from .extensions import db
from .models import RefreshToken, User, utc_now


def hash_password(password: str) -> str:
    hashed = bcrypt.hashpw(password.encode("utf-8"), bcrypt.gensalt())
    return hashed.decode("utf-8")


def verify_password(password: str, password_hash: str) -> bool:
    if not password_hash:
        return False
    try:
        return bcrypt.checkpw(password.encode("utf-8"), password_hash.encode("utf-8"))
    except ValueError:
        return False


def hash_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def create_access_token(user: User) -> str:
    now = utc_now()
    exp = now + current_app.config["JWT_ACCESS_EXPIRES"]
    payload = {
        "sub": str(user.id),
        "family_id": user.family_id,
        "access_level": user.access_level,
        "status": user.status,
        "token_type": "access",
        "jti": secrets.token_hex(16),
        "iat": int(now.timestamp()),
        "exp": int(exp.timestamp()),
    }
    return jwt.encode(
        payload,
        current_app.config["JWT_SECRET_KEY"],
        algorithm="HS256",
    )


def issue_refresh_token(user: User) -> tuple[str, RefreshToken]:
    """Create and stage a new refresh token row (caller commits transaction)."""
    raw_token = secrets.token_urlsafe(48)
    now = utc_now()
    row = RefreshToken(
        user_id=user.id,
        token_hash=hash_token(raw_token),
        expires_at=now + current_app.config["JWT_REFRESH_EXPIRES"],
    )
    db.session.add(row)
    db.session.flush()
    return raw_token, row


def revoke_all_user_refresh_tokens(user_id: int) -> None:
    now = utc_now()
    RefreshToken.query.filter(
        RefreshToken.user_id == user_id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now}, synchronize_session=False)


def decode_access_token(token: str) -> dict:
    try:
        payload = jwt.decode(
            token,
            current_app.config["JWT_SECRET_KEY"],
            algorithms=["HS256"],
        )
    except jwt.ExpiredSignatureError as exc:
        raise ApiError("token_expired", "Access token has expired.", 401) from exc
    except jwt.InvalidTokenError as exc:
        raise ApiError("invalid_token", "Invalid access token.", 401) from exc

    if payload.get("token_type") != "access":
        raise ApiError("invalid_token", "Invalid access token type.", 401)
    return payload


def _origin_from_url(raw_url: str | None) -> str | None:
    if not raw_url:
        return None
    parsed = urlparse(raw_url.strip())
    if not parsed.scheme or not parsed.netloc:
        return None
    return f"{parsed.scheme.lower()}://{parsed.netloc.lower()}"


def _allowed_cookie_origins() -> set[str]:
    allowed: set[str] = set()
    req_origin = _origin_from_url(request.host_url)
    if req_origin:
        allowed.add(req_origin)
    public_origin = _origin_from_url(current_app.config.get("APP_PUBLIC_URL"))
    if public_origin:
        allowed.add(public_origin)
    cors_origins = current_app.config.get("CORS_ORIGINS")
    if isinstance(cors_origins, list):
        for origin in cors_origins:
            norm = _origin_from_url(origin)
            if norm:
                allowed.add(norm)
    return allowed


def verify_cookie_request_origin() -> None:
    """Guard cookie-authenticated mutations against cross-site request forgery."""
    req_origin = _origin_from_url(request.headers.get("Origin")) or _origin_from_url(
        request.headers.get("Referer")
    )
    if req_origin is None:
        if current_app.config.get("TESTING") or current_app.debug:
            return
        raise ApiError("forbidden", "Origin verification failed.", 403)

    allowed = _allowed_cookie_origins()
    if req_origin in allowed:
        return

    if current_app.debug and (
        req_origin.startswith("http://localhost:")
        or req_origin == "http://localhost"
        or req_origin.startswith("http://127.0.0.1:")
        or req_origin == "http://127.0.0.1"
    ):
        return

    raise ApiError("forbidden", "Origin verification failed.", 403)


def _cookie_security_flags() -> tuple[bool, str]:
    samesite = current_app.config.get("AUTH_COOKIE_SAMESITE", "Lax")
    secure = bool(
        current_app.config.get("AUTH_COOKIE_SECURE", False)
        or request.is_secure
        or samesite.lower() == "none"
    )
    return secure, samesite


def set_auth_cookies(
    response: Response, *, access_token: str, refresh_token: str
) -> None:
    secure, samesite = _cookie_security_flags()
    access_max_age = int(current_app.config["JWT_ACCESS_EXPIRES"].total_seconds())
    refresh_max_age = int(current_app.config["JWT_REFRESH_EXPIRES"].total_seconds())

    response.set_cookie(
        current_app.config["AUTH_ACCESS_COOKIE_NAME"],
        access_token,
        max_age=access_max_age,
        httponly=True,
        secure=secure,
        samesite=samesite,
        path="/api/v1",
    )
    response.set_cookie(
        current_app.config["AUTH_REFRESH_COOKIE_NAME"],
        refresh_token,
        max_age=refresh_max_age,
        httponly=True,
        secure=secure,
        samesite=samesite,
        path="/api/v1/auth",
    )


def clear_auth_cookies(response: Response) -> None:
    secure, samesite = _cookie_security_flags()
    response.delete_cookie(
        current_app.config["AUTH_ACCESS_COOKIE_NAME"],
        httponly=True,
        secure=secure,
        samesite=samesite,
        path="/api/v1",
    )
    response.delete_cookie(
        current_app.config["AUTH_REFRESH_COOKIE_NAME"],
        httponly=True,
        secure=secure,
        samesite=samesite,
        path="/api/v1/auth",
    )


def _extract_access_token() -> tuple[str, bool]:
    auth_header = request.headers.get("Authorization", "")
    if auth_header.startswith("Bearer "):
        token = auth_header[7:].strip()
        if not token:
            raise ApiError("unauthorized", "Authentication required.", 401)
        return token, False

    cookie_name = current_app.config["AUTH_ACCESS_COOKIE_NAME"]
    cookie_token = request.cookies.get(cookie_name, "").strip()
    if cookie_token:
        return cookie_token, True

    raise ApiError("unauthorized", "Authentication required.", 401)


def authenticate_current_user(
    *, allow_pending: bool = False, allowed_access_levels: tuple[str, ...] | None = None
) -> User:
    token, via_cookie = _extract_access_token()
    if via_cookie and request.method in ("POST", "PUT", "PATCH", "DELETE"):
        verify_cookie_request_origin()
    payload = decode_access_token(token)

    try:
        user_id = int(payload["sub"])
    except (KeyError, TypeError, ValueError) as exc:
        raise ApiError("invalid_token", "Invalid token subject.", 401) from exc

    user = db.session.get(User, user_id)
    if user is None:
        raise ApiError("unauthorized", "User account no longer exists.", 401)

    if user.status in ("rejected", "removed", "suspended"):
        raise ApiError(
            "account_inactive",
            f"Your account is {user.status} and cannot access the system.",
            403,
        )

    if user.status == "pending" and not allow_pending:
        raise ApiError(
            "approval_pending",
            "Your account is waiting for Family Head approval.",
            403,
        )

    if user.status not in ("active", "pending"):
        raise ApiError("account_inactive", "Account cannot access the system.", 403)

    if allowed_access_levels and user.access_level not in allowed_access_levels:
        raise ApiError(
            "forbidden",
            "You do not have permission to perform this action.",
            403,
        )

    g.current_user = user
    return user


def require_auth(*, allow_pending: bool = False):
    def decorator(fn):
        @wraps(fn)
        def wrapper(*args, **kwargs):
            authenticate_current_user(allow_pending=allow_pending)
            return fn(*args, **kwargs)

        return wrapper

    return decorator


def require_super_admin(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        authenticate_current_user(
            allow_pending=False,
            allowed_access_levels=("super_admin",),
        )
        return fn(*args, **kwargs)

    return wrapper


def require_active_family_user(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        user = authenticate_current_user(
            allow_pending=False,
            allowed_access_levels=("family_head", "member"),
        )
        if user.family_id is None:
            raise ApiError("forbidden", "User does not belong to a family.", 403)
        return fn(*args, **kwargs)

    return wrapper


def require_family_head(fn):
    @wraps(fn)
    def wrapper(*args, **kwargs):
        user = authenticate_current_user(
            allow_pending=False,
            allowed_access_levels=("family_head",),
        )
        if user.family_id is None:
            raise ApiError("forbidden", "User does not belong to a family.", 403)
        return fn(*args, **kwargs)

    return wrapper


def ensure_utc(dt: datetime | None) -> datetime | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        return dt.replace(tzinfo=timezone.utc)
    return dt.astimezone(timezone.utc)
