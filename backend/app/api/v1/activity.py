from datetime import datetime, timedelta, timezone

from flask import Blueprint, g, request
from sqlalchemy import or_
from sqlalchemy.orm import selectinload

from ...errors import ApiError
from ...models import ActivityLog, User
from ...security import require_active_family_user
from ...serializers import serialize_activity
from ...utils import paginate_query

activity_bp = Blueprint("activity", __name__, url_prefix="/activity")

ACTION_FILTERS = {
    "expense_uploaded": ("expense_uploaded",),
    "uploaded": ("expense_uploaded",),
    "expense_edited": ("expense_edited",),
    "edited": ("expense_edited",),
    "expense_cleared_full": ("expense_cleared_full",),
    "expense_cleared_partial": ("expense_cleared_partial",),
    "cleared": ("expense_cleared_full", "expense_cleared_partial"),
    "earning_added": ("earning_added",),
    "earning_edited": ("earning_edited",),
    "earning_voided": ("earning_voided",),
    "earnings": ("earning_added", "earning_edited", "earning_voided"),
    "earning": ("earning_added", "earning_edited", "earning_voided"),
    "join_requested": ("join_requested",),
    "member_approved": ("member_approved",),
    "member_rejected": ("member_rejected",),
    "member_removed": ("member_removed",),
    "can_clear_changed": ("can_clear_changed",),
    "member": (
        "join_requested",
        "member_approved",
        "member_rejected",
        "member_removed",
        "can_clear_changed",
    ),
}


def _parse_date_param(raw: str, *, end_of_day: bool = False) -> datetime:
    try:
        if len(raw) == 10:
            dt = datetime.strptime(raw, "%Y-%m-%d").replace(tzinfo=timezone.utc)
            if end_of_day:
                return dt + timedelta(days=1)
            return dt
        parsed = datetime.fromisoformat(raw.replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed.astimezone(timezone.utc)
    except ValueError as exc:
        raise ApiError(
            "validation_error",
            "Date filters must be YYYY-MM-DD or ISO-8601 timestamps.",
            400,
        ) from exc


@activity_bp.get("")
@require_active_family_user
def list_activity():
    current_user: User = g.current_user
    query = ActivityLog.query.options(
        selectinload(ActivityLog.actor),
        selectinload(ActivityLog.target_user),
    ).filter(ActivityLog.family_id == current_user.family_id)

    q = request.args.get("q", "").strip()
    if q:
        query = query.filter(ActivityLog.summary.ilike(f"%{q}%"))

    action = request.args.get("action", "").strip().lower()
    if action:
        mapped = ACTION_FILTERS.get(action)
        if mapped is None:
            raise ApiError("validation_error", f"Unknown action filter '{action}'.", 400)
        query = query.filter(ActivityLog.action.in_(mapped))

    member_id_raw = request.args.get("member_id", "").strip()
    if member_id_raw:
        try:
            member_id = int(member_id_raw)
        except ValueError as exc:
            raise ApiError("validation_error", "member_id must be an integer.", 400) from exc
        query = query.filter(
            or_(
                ActivityLog.actor_id == member_id,
                ActivityLog.target_user_id == member_id,
            )
        )

    date_from = request.args.get("date_from", "").strip()
    if date_from:
        query = query.filter(ActivityLog.created_at >= _parse_date_param(date_from))

    date_to = request.args.get("date_to", "").strip()
    if date_to:
        is_date_only = len(date_to) == 10
        bound = _parse_date_param(date_to, end_of_day=is_date_only)
        if is_date_only:
            query = query.filter(ActivityLog.created_at < bound)
        else:
            query = query.filter(ActivityLog.created_at <= bound)

    query = query.order_by(ActivityLog.created_at.desc(), ActivityLog.id.desc())
    pagination = paginate_query(query, default_per_page=20)

    return {
        "items": [serialize_activity(row) for row in pagination.items],
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
    }, 200
