from datetime import datetime, timezone

from flask import request

from .errors import ApiError
from .extensions import db
from .models import ActivityLog


def to_utc_iso(dt: datetime | None) -> str | None:
    if dt is None:
        return None
    if dt.tzinfo is None:
        dt = dt.replace(tzinfo=timezone.utc)
    else:
        dt = dt.astimezone(timezone.utc)
    return dt.isoformat().replace("+00:00", "Z")


def get_json_body() -> dict:
    data = request.get_json(silent=True)
    if not isinstance(data, dict):
        raise ApiError("invalid_json", "Request body must be a JSON object.", 400)
    return data


def paginate_query(query, default_per_page: int = 20, max_per_page: int = 100):
    try:
        page = int(request.args.get("page", 1))
        per_page = int(request.args.get("per_page", default_per_page))
    except ValueError as exc:
        raise ApiError("invalid_pagination", "page and per_page must be integers.", 400) from exc

    if page < 1:
        raise ApiError("invalid_pagination", "page must be >= 1.", 400)
    if per_page < 1 or per_page > max_per_page:
        raise ApiError(
            "invalid_pagination",
            f"per_page must be between 1 and {max_per_page}.",
            400,
        )

    pagination = query.paginate(page=page, per_page=per_page, error_out=False)
    return pagination


def record_activity(
    *,
    family_id: int,
    action: str,
    summary: str,
    actor_id: int | None = None,
    target_user_id: int | None = None,
    expense_id: int | None = None,
    earning_id: int | None = None,
    details: dict | None = None,
) -> ActivityLog:
    """Stage an immutable activity log row inside the active database transaction."""
    entry = ActivityLog(
        family_id=family_id,
        actor_id=actor_id,
        target_user_id=target_user_id,
        expense_id=expense_id,
        earning_id=earning_id,
        action=action,
        summary=summary,
        details=details,
    )
    db.session.add(entry)
    return entry
