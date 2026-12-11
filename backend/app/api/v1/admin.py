from flask import Blueprint, g, request
from sqlalchemy import case, func, or_

from ...errors import ApiError
from ...extensions import db
from ...models import Family, User, generate_family_code, utc_now
from ...security import require_super_admin, revoke_all_user_refresh_tokens
from ...serializers import serialize_family, serialize_user
from ...utils import get_json_body, paginate_query, record_activity

admin_bp = Blueprint("admin", __name__, url_prefix="/admin")


@admin_bp.get("/families")
@require_super_admin
def list_families():
    query = Family.query
    q = request.args.get("q", "").strip()
    if q:
        like = f"%{q}%"
        query = query.filter(or_(Family.name.ilike(like), Family.code.ilike(like)))

    is_active_param = request.args.get("is_active")
    if is_active_param is not None and is_active_param != "":
        lowered = is_active_param.lower()
        if lowered == "true":
            query = query.filter(Family.is_active.is_(True))
        elif lowered == "false":
            query = query.filter(Family.is_active.is_(False))
        else:
            raise ApiError("validation_error", "is_active must be true or false.", 400)

    query = query.order_by(Family.created_at.desc(), Family.id.desc())
    pagination = paginate_query(query)

    family_ids = [f.id for f in pagination.items]
    counts_by_family: dict[int, tuple[int, int]] = {}
    if family_ids:
        rows = (
            db.session.query(
                User.family_id,
                func.sum(case((User.status == "active", 1), else_=0)),
                func.sum(case((User.status == "pending", 1), else_=0)),
            )
            .filter(User.family_id.in_(family_ids))
            .group_by(User.family_id)
            .all()
        )
        for fam_id, active_cnt, pending_cnt in rows:
            counts_by_family[fam_id] = (int(active_cnt or 0), int(pending_cnt or 0))

    items = [
        serialize_family(
            fam,
            active_member_count=counts_by_family.get(fam.id, (0, 0))[0],
            pending_request_count=counts_by_family.get(fam.id, (0, 0))[1],
        )
        for fam in pagination.items
    ]

    return {
        "items": items,
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
    }, 200


@admin_bp.post("/families")
@require_super_admin
def create_family():
    data = get_json_body()
    name = str(data.get("name", "")).strip()
    if not name or len(name) > 100:
        raise ApiError(
            "validation_error",
            "Family name must be between 1 and 100 characters.",
            400,
        )

    code = None
    for _ in range(10):
        candidate = generate_family_code()
        if Family.query.filter_by(code=candidate).first() is None:
            code = candidate
            break
    if code is None:
        raise ApiError("internal_error", "Could not generate a unique family code.", 500)

    family = Family(
        name=name,
        code=code,
        is_active=True,
        created_by_id=g.current_user.id,
    )
    db.session.add(family)
    db.session.commit()

    return {
        "family": serialize_family(
            family, active_member_count=0, pending_request_count=0
        )
    }, 201


@admin_bp.post("/families/<int:family_id>/deactivate")
@require_super_admin
def deactivate_family(family_id: int):
    family = db.session.get(Family, family_id)
    if family is None:
        raise ApiError("not_found", "Family not found.", 404)

    if family.is_active:
        family.is_active = False
        family.deactivated_at = utc_now()
        db.session.commit()

    return {"family": serialize_family(family)}, 200


@admin_bp.get("/users")
@require_super_admin
def list_users():
    query = User.query.filter(User.access_level != "super_admin")

    q = request.args.get("q", "").strip()
    if q:
        like = f"%{q}%"
        query = query.filter(
            or_(
                User.name.ilike(like),
                User.email.ilike(like),
                User.role_label.ilike(like),
            )
        )

    status = request.args.get("status", "").strip()
    if status:
        query = query.filter(User.status == status)

    family_id_raw = request.args.get("family_id", "").strip()
    if family_id_raw:
        try:
            fam_id = int(family_id_raw)
        except ValueError as exc:
            raise ApiError("validation_error", "family_id must be an integer.", 400) from exc
        query = query.filter(User.family_id == fam_id)

    can_clear_raw = request.args.get("can_clear", "").strip()
    if can_clear_raw:
        if can_clear_raw.lower() == "true":
            query = query.filter(User.can_clear.is_(True))
        elif can_clear_raw.lower() == "false":
            query = query.filter(User.can_clear.is_(False))
        else:
            raise ApiError("validation_error", "can_clear must be true or false.", 400)

    query = query.order_by(User.created_at.desc(), User.id.desc())
    pagination = paginate_query(query)

    return {
        "items": [serialize_user(u, include_family_name=True) for u in pagination.items],
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
    }, 200


@admin_bp.patch("/users/<int:user_id>/can-clear")
@require_super_admin
def set_user_can_clear(user_id: int):
    data = get_json_body()
    if "can_clear" not in data or not isinstance(data["can_clear"], bool):
        raise ApiError("validation_error", "can_clear must be a boolean.", 400)

    target = db.session.get(User, user_id)
    if target is None:
        raise ApiError("not_found", "User not found.", 404)
    if target.access_level == "super_admin" or target.family_id is None:
        raise ApiError(
            "validation_error",
            "can_clear can only be configured for family users.",
            400,
        )
    if target.status in ("rejected", "removed"):
        raise ApiError(
            "validation_error",
            f"Cannot update can_clear for a {target.status} user.",
            400,
        )

    new_val: bool = data["can_clear"]
    old_val: bool = target.can_clear
    if new_val != old_val:
        target.can_clear = new_val
        record_activity(
            family_id=target.family_id,
            actor_id=g.current_user.id,
            target_user_id=target.id,
            action="can_clear_changed",
            summary=(
                f"System admin {'allowed' if new_val else 'revoked'} "
                f"clearing permission for {target.name}"
            ),
            details={
                "old_can_clear": old_val,
                "new_can_clear": new_val,
                "target_name": target.name,
                "target_role": target.role_label,
            },
        )
        db.session.commit()

    return {"user": serialize_user(target, include_family_name=True)}, 200


@admin_bp.patch("/users/<int:user_id>/suspend")
@require_super_admin
def suspend_user(user_id: int):
    data = get_json_body()
    suspended = data.get("suspended", True)
    if not isinstance(suspended, bool):
        raise ApiError("validation_error", "suspended must be a boolean.", 400)

    target = db.session.get(User, user_id)
    if target is None:
        raise ApiError("not_found", "User not found.", 404)
    if target.id == g.current_user.id or target.access_level == "super_admin":
        raise ApiError("forbidden", "Cannot suspend a Super Admin account.", 403)

    if suspended:
        if target.status in ("rejected", "removed"):
            raise ApiError(
                "validation_error",
                f"Cannot suspend a {target.status} user.",
                400,
            )
        target.status = "suspended"
        revoke_all_user_refresh_tokens(target.id)
    else:
        if target.status != "suspended":
            raise ApiError("validation_error", "User is not currently suspended.", 400)
        target.status = "active" if target.joined_at is not None else "pending"

    db.session.commit()
    return {"user": serialize_user(target, include_family_name=True)}, 200
