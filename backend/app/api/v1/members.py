from flask import Blueprint, g, request
from sqlalchemy import or_

from ...errors import ApiError
from ...extensions import db
from ...models import Family, User, utc_now
from ...security import (
    require_active_family_user,
    require_family_head,
    revoke_all_user_refresh_tokens,
)
from ...serializers import serialize_user
from ...utils import paginate_query, record_activity

members_bp = Blueprint("members", __name__, url_prefix="/members")


@members_bp.get("")
@require_active_family_user
def list_members():
    current_user: User = g.current_user
    family = db.session.get(Family, current_user.family_id)
    if family is None:
        raise ApiError("not_found", "Family not found.", 404)

    query = User.query.filter(
        User.family_id == current_user.family_id,
        User.status == "active",
    )

    q = request.args.get("q", "").strip()
    if q:
        like = f"%{q}%"
        query = query.filter(
            or_(User.name.ilike(like), User.role_label.ilike(like))
        )

    query = query.order_by(User.joined_at.asc(), User.id.asc())
    pagination = paginate_query(query)

    pending_count = 0
    if current_user.access_level == "family_head":
        pending_count = User.query.filter_by(
            family_id=current_user.family_id,
            status="pending",
        ).count()

    family_info = {
        "id": family.id,
        "name": family.name,
        "is_active": family.is_active,
        "code": family.code if current_user.access_level == "family_head" else None,
    }

    return {
        "items": [serialize_user(u) for u in pagination.items],
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
        "family": family_info,
        "pending_count": pending_count,
    }, 200


@members_bp.get("/requests")
@require_family_head
def list_join_requests():
    current_user: User = g.current_user
    query = User.query.filter(
        User.family_id == current_user.family_id,
        User.status == "pending",
    ).order_by(User.created_at.desc(), User.id.desc())

    pagination = paginate_query(query)
    return {
        "items": [serialize_user(u) for u in pagination.items],
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
    }, 200


@members_bp.post("/requests/<int:user_id>/approve")
@require_family_head
def approve_join_request(user_id: int):
    current_user: User = g.current_user
    target = User.query.filter_by(
        id=user_id,
        family_id=current_user.family_id,
    ).first()
    if target is None:
        raise ApiError("not_found", "Join request not found.", 404)
    if target.status != "pending":
        raise ApiError(
            "invalid_state",
            f"Cannot approve a user with status '{target.status}'.",
            400,
        )

    target.status = "active"
    target.joined_at = utc_now()
    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        target_user_id=target.id,
        action="member_approved",
        summary=f"{current_user.role_label} approved {target.role_label}'s join request",
        details={
            "target_name": target.name,
            "target_role": target.role_label,
        },
    )
    db.session.commit()
    return {"member": serialize_user(target)}, 200


@members_bp.post("/requests/<int:user_id>/reject")
@require_family_head
def reject_join_request(user_id: int):
    current_user: User = g.current_user
    target = User.query.filter_by(
        id=user_id,
        family_id=current_user.family_id,
    ).first()
    if target is None:
        raise ApiError("not_found", "Join request not found.", 404)
    if target.status != "pending":
        raise ApiError(
            "invalid_state",
            f"Cannot reject a user with status '{target.status}'.",
            400,
        )

    target.status = "rejected"
    revoke_all_user_refresh_tokens(target.id)
    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        target_user_id=target.id,
        action="member_rejected",
        summary=f"{current_user.role_label} rejected {target.role_label}'s join request",
        details={
            "target_name": target.name,
            "target_role": target.role_label,
        },
    )
    db.session.commit()
    return {"member": serialize_user(target)}, 200


@members_bp.post("/<int:user_id>/remove")
@require_family_head
def remove_member(user_id: int):
    current_user: User = g.current_user
    target = User.query.filter_by(
        id=user_id,
        family_id=current_user.family_id,
    ).first()
    if target is None:
        raise ApiError("not_found", "Member not found.", 404)
    if target.id == current_user.id:
        raise ApiError("validation_error", "Family Head cannot remove themselves.", 400)
    if target.status != "active":
        raise ApiError(
            "invalid_state",
            f"Cannot remove a user with status '{target.status}'.",
            400,
        )

    target.status = "removed"
    target.can_clear = False
    revoke_all_user_refresh_tokens(target.id)
    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        target_user_id=target.id,
        action="member_removed",
        summary=f"{current_user.role_label} removed {target.name} ({target.role_label})",
        details={
            "target_name": target.name,
            "target_role": target.role_label,
        },
    )
    db.session.commit()
    return {"member": serialize_user(target)}, 200
