from datetime import date, datetime, timedelta, timezone

from flask import Blueprint, g, request
from sqlalchemy import func, or_
from sqlalchemy.orm import selectinload

from ...errors import ApiError
from ...extensions import db
from ...models import (
    EARNING_SOURCES,
    EARNING_STATUSES,
    EARNING_TYPES,
    Clearing,
    Earning,
    Expense,
    User,
    utc_now,
)
from ...security import ensure_utc, require_active_family_user
from ...serializers import serialize_earning
from ...utils import get_json_body, paginate_query, record_activity

earnings_bp = Blueprint("earnings", __name__, url_prefix="/earnings")

_SOURCE_LOOKUP = {s.lower(): s for s in EARNING_SOURCES}
_TYPE_LOOKUP = {
    "one_time": "one_time",
    "one-time": "one_time",
    "onetime": "one_time",
    "monthly": "monthly",
}


def _parse_tz_offset(raw_val) -> int:
    if raw_val is None or str(raw_val).strip() == "":
        return 0
    try:
        offset = int(raw_val)
    except (TypeError, ValueError) as exc:
        raise ApiError(
            "validation_error",
            "tz_offset_minutes must be an integer.",
            400,
        ) from exc
    if isinstance(raw_val, bool) or offset < -840 or offset > 840:
        raise ApiError(
            "validation_error",
            "tz_offset_minutes must be between -840 and 840.",
            400,
        )
    return offset


def _local_today(tz_offset_minutes: int) -> date:
    tz = timezone(timedelta(minutes=tz_offset_minutes))
    return utc_now().astimezone(tz).date()


def _parse_month_key(month_str: str) -> tuple[int, int, date, date]:
    try:
        year_s, mon_s = month_str.split("-")
        year = int(year_s)
        month = int(mon_s)
        if not (1 <= month <= 12):
            raise ValueError
    except ValueError as exc:
        raise ApiError(
            "validation_error",
            "month must be formatted as YYYY-MM.",
            400,
        ) from exc
    start_d = date(year, month, 1)
    end_d = date(year + 1, 1, 1) if month == 12 else date(year, month + 1, 1)
    return year, month, start_d, end_d


def _utc_bounds_for_month(
    start_d: date, end_d: date, tz_offset_minutes: int
) -> tuple[datetime, datetime]:
    tz = timezone(timedelta(minutes=tz_offset_minutes))
    start_local = datetime(start_d.year, start_d.month, 1, tzinfo=tz)
    end_local = datetime(end_d.year, end_d.month, 1, tzinfo=tz)
    return start_local.astimezone(timezone.utc), end_local.astimezone(timezone.utc)


def _shift_month(year: int, month: int, delta: int) -> tuple[int, int]:
    total_months = year * 12 + (month - 1) + delta
    new_year, new_zero_month = divmod(total_months, 12)
    return new_year, new_zero_month + 1


def _normalize_source(raw) -> str:
    val = str(raw or "").strip().lower()
    canonical = _SOURCE_LOOKUP.get(val)
    if canonical is None:
        raise ApiError(
            "validation_error",
            f"source must be one of: {', '.join(EARNING_SOURCES)}.",
            400,
        )
    return canonical


def _normalize_type(raw) -> str:
    val = str(raw or "").strip().lower()
    canonical = _TYPE_LOOKUP.get(val)
    if canonical is None:
        raise ApiError(
            "validation_error",
            f"type must be one of: {', '.join(EARNING_TYPES)}.",
            400,
        )
    return canonical


def _normalize_note(raw) -> str:
    if raw is None:
        return ""
    note = str(raw).strip()
    if len(note) > 100:
        raise ApiError(
            "validation_error",
            "Note must be 100 characters or fewer.",
            400,
        )
    return note


def _validate_positive_int(value, field_name: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 1:
        raise ApiError(
            "validation_error",
            f"{field_name} must be a whole integer greater than 0.",
            400,
        )
    return value


def _parse_received_on(raw, tz_offset_minutes: int) -> date:
    if raw is None or str(raw).strip() == "":
        return _local_today(tz_offset_minutes)
    raw_str = str(raw).strip()
    try:
        parsed = datetime.strptime(raw_str, "%Y-%m-%d").date()
    except ValueError as exc:
        raise ApiError(
            "validation_error",
            "received_on must be formatted as YYYY-MM-DD.",
            400,
        ) from exc

    if parsed > _local_today(tz_offset_minutes):
        raise ApiError(
            "validation_error",
            "Received date cannot be in the future.",
            400,
        )
    return parsed


def _resolve_earned_by(current_user: User, raw_user_id) -> User:
    if raw_user_id is None or raw_user_id == "":
        return current_user
    if isinstance(raw_user_id, bool) or not isinstance(raw_user_id, int):
        raise ApiError(
            "validation_error",
            "earned_by_user_id must be an integer.",
            400,
        )
    if raw_user_id != current_user.id and current_user.access_level != "family_head":
        raise ApiError(
            "forbidden",
            "Only the Family Head can add earnings on behalf of another member.",
            403,
        )
    target = User.query.filter_by(
        id=raw_user_id,
        family_id=current_user.family_id,
        status="active",
    ).first()
    if target is None:
        raise ApiError("not_found", "Active family member not found.", 404)
    return target


@earnings_bp.get("")
@require_active_family_user
def list_earnings():
    current_user: User = g.current_user
    family_id = current_user.family_id
    tz_offset_minutes = _parse_tz_offset(request.args.get("tz_offset_minutes"))

    query = (
        Earning.query.options(
            selectinload(Earning.earned_by),
            selectinload(Earning.added_by),
        )
        .filter(Earning.family_id == family_id)
    )

    q = request.args.get("q", "").strip()
    if q:
        like = f"%{q}%"
        query = query.filter(
            or_(Earning.source.ilike(like), Earning.note.ilike(like))
        )

    month = request.args.get("month", "").strip()
    if month:
        _, _, start_d, end_d = _parse_month_key(month)
        query = query.filter(
            Earning.received_on >= start_d, Earning.received_on < end_d
        )

    source_raw = request.args.get("source", "").strip()
    if source_raw:
        canonical_source = _normalize_source(source_raw)
        query = query.filter(Earning.source == canonical_source)

    member_id_raw = request.args.get("member_id", "").strip()
    if member_id_raw:
        try:
            member_id = int(member_id_raw)
        except ValueError as exc:
            raise ApiError(
                "validation_error", "member_id must be an integer.", 400
            ) from exc
        query = query.filter(Earning.earned_by_user_id == member_id)

    status_raw = request.args.get("status", "").strip().lower()
    if status_raw:
        if status_raw not in EARNING_STATUSES:
            raise ApiError(
                "validation_error",
                "status must be one of: active, voided.",
                400,
            )
        query = query.filter(Earning.status == status_raw)

    active_totals = (
        query.filter(Earning.status == "active")
        .with_entities(
            func.count(Earning.id),
            func.coalesce(func.sum(Earning.amount), 0),
        )
        .one()
    )
    active_count = int(active_totals[0] or 0)
    active_total = int(active_totals[1] or 0)

    ordered = query.order_by(Earning.received_on.desc(), Earning.id.desc())
    pagination = paginate_query(ordered, default_per_page=20)

    month_rows = (
        db.session.query(Earning.received_on)
        .filter(Earning.family_id == family_id)
        .order_by(Earning.received_on.desc())
        .all()
    )
    current_month_key = _local_today(tz_offset_minutes).strftime("%Y-%m")
    available_months: list[str] = [current_month_key]
    seen_months = {current_month_key}
    for (rec_date,) in month_rows:
        key = rec_date.strftime("%Y-%m")
        if key not in seen_months:
            seen_months.add(key)
            available_months.append(key)
    available_months.sort(reverse=True)

    return {
        "items": [serialize_earning(item) for item in pagination.items],
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
        "summary": {
            "active_count": active_count,
            "earned_amount": active_total,
        },
        "available_months": available_months,
    }, 200


@earnings_bp.get("/summary")
@require_active_family_user
def earnings_summary():
    current_user: User = g.current_user
    family_id = current_user.family_id
    tz_offset_minutes = _parse_tz_offset(request.args.get("tz_offset_minutes"))

    month_param = request.args.get("month", "").strip()
    if not month_param:
        month_param = _local_today(tz_offset_minutes).strftime("%Y-%m")
    year, month_num, start_d, end_d = _parse_month_key(month_param)
    start_utc, end_utc = _utc_bounds_for_month(start_d, end_d, tz_offset_minutes)

    earned_row = (
        db.session.query(
            func.count(Earning.id),
            func.coalesce(func.sum(Earning.amount), 0),
        )
        .filter(
            Earning.family_id == family_id,
            Earning.status == "active",
            Earning.received_on >= start_d,
            Earning.received_on < end_d,
        )
        .one()
    )
    entry_count = int(earned_row[0] or 0)
    earned = int(earned_row[1] or 0)

    paid = int(
        db.session.query(func.coalesce(func.sum(Clearing.amount), 0))
        .filter(
            Clearing.family_id == family_id,
            Clearing.created_at >= start_utc,
            Clearing.created_at < end_utc,
        )
        .scalar()
        or 0
    )

    uploaded = int(
        db.session.query(func.coalesce(func.sum(Expense.amount), 0))
        .filter(
            Expense.family_id == family_id,
            Expense.created_at >= start_utc,
            Expense.created_at < end_utc,
        )
        .scalar()
        or 0
    )

    # 6-month series ending at the requested month
    first_y, first_m = _shift_month(year, month_num, -5)
    series_start_d = date(first_y, first_m, 1)
    series_start_utc, _ = _utc_bounds_for_month(
        series_start_d, end_d, tz_offset_minutes
    )

    earned_by_month: dict[str, int] = {}
    for rec_date, amt in (
        db.session.query(Earning.received_on, Earning.amount)
        .filter(
            Earning.family_id == family_id,
            Earning.status == "active",
            Earning.received_on >= series_start_d,
            Earning.received_on < end_d,
        )
        .all()
    ):
        k = rec_date.strftime("%Y-%m")
        earned_by_month[k] = earned_by_month.get(k, 0) + int(amt)

    tz = timezone(timedelta(minutes=tz_offset_minutes))
    paid_by_month: dict[str, int] = {}
    for c_dt, amt in (
        db.session.query(Clearing.created_at, Clearing.amount)
        .filter(
            Clearing.family_id == family_id,
            Clearing.created_at >= series_start_utc,
            Clearing.created_at < end_utc,
        )
        .all()
    ):
        k = ensure_utc(c_dt).astimezone(tz).strftime("%Y-%m")
        paid_by_month[k] = paid_by_month.get(k, 0) + int(amt)

    series = []
    for offset in range(-5, 1):
        sy, sm = _shift_month(year, month_num, offset)
        key = f"{sy:04d}-{sm:02d}"
        short_label = datetime(sy, sm, 1).strftime("%b")
        series.append(
            {
                "month": key,
                "label": short_label,
                "earned": earned_by_month.get(key, 0),
                "paid": paid_by_month.get(key, 0),
            }
        )

    return {
        "month": month_param,
        "label": datetime(year, month_num, 1).strftime("%B %Y"),
        "entry_count": entry_count,
        "earned": earned,
        "paid": paid,
        "uploaded": uploaded,
        "left_now": earned - paid,
        "free_after_bills": earned - uploaded,
        "series": series,
    }, 200


@earnings_bp.post("")
@require_active_family_user
def create_earning():
    current_user: User = g.current_user
    data = get_json_body()

    tz_offset_minutes = _parse_tz_offset(
        data.get("tz_offset_minutes", request.args.get("tz_offset_minutes"))
    )
    source = _normalize_source(data.get("source"))
    note = _normalize_note(data.get("note"))
    amount = _validate_positive_int(data.get("amount"), "amount")
    received_on = _parse_received_on(data.get("received_on"), tz_offset_minutes)
    earning_type = _normalize_type(data.get("type", "one_time"))
    earned_by = _resolve_earned_by(current_user, data.get("earned_by_user_id"))

    earning = Earning(
        family_id=current_user.family_id,
        earned_by_user_id=earned_by.id,
        added_by_user_id=current_user.id,
        source=source,
        note=note,
        amount=amount,
        received_on=received_on,
        type=earning_type,
        status="active",
    )
    db.session.add(earning)
    db.session.flush()

    summary_text = (
        f"{current_user.role_label} added {source} earning"
        if earned_by.id == current_user.id
        else f"{current_user.role_label} added {source} earning for {earned_by.role_label}"
    )
    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        target_user_id=earned_by.id,
        earning_id=earning.id,
        action="earning_added",
        summary=summary_text,
        details={
            "source": earning.source,
            "note": earning.note,
            "amount": earning.amount,
            "received_on": earning.received_on.isoformat(),
            "type": earning.type,
            "earned_by_role": earned_by.role_label,
            "added_by_role": current_user.role_label,
        },
    )
    db.session.commit()

    return {"earning": serialize_earning(earning)}, 201


@earnings_bp.patch("/<int:earning_id>")
@require_active_family_user
def edit_earning(earning_id: int):
    current_user: User = g.current_user
    earning = (
        Earning.query.options(
            selectinload(Earning.earned_by),
            selectinload(Earning.added_by),
        )
        .filter_by(id=earning_id, family_id=current_user.family_id)
        .first()
    )
    if earning is None:
        raise ApiError("not_found", "Earning not found.", 404)

    if (
        earning.added_by_user_id != current_user.id
        and current_user.access_level != "family_head"
    ):
        raise ApiError(
            "forbidden",
            "Only the Family Head or the member who added this earning can edit it.",
            403,
        )

    if earning.status == "voided":
        raise ApiError(
            "cannot_edit_voided_earning",
            "Voided earnings cannot be edited.",
            400,
        )

    data = get_json_body()
    tz_offset_minutes = _parse_tz_offset(
        data.get("tz_offset_minutes", request.args.get("tz_offset_minutes"))
    )
    changes: dict[str, dict] = {}

    if "source" in data:
        new_source = _normalize_source(data.get("source"))
        if new_source != earning.source:
            changes["source"] = {"old": earning.source, "new": new_source}
            earning.source = new_source

    if "note" in data:
        new_note = _normalize_note(data.get("note"))
        if new_note != earning.note:
            changes["note"] = {"old": earning.note, "new": new_note}
            earning.note = new_note

    if "amount" in data:
        new_amount = _validate_positive_int(data.get("amount"), "amount")
        if new_amount != earning.amount:
            changes["amount"] = {"old": earning.amount, "new": new_amount}
            earning.amount = new_amount

    if "received_on" in data:
        new_date = _parse_received_on(data.get("received_on"), tz_offset_minutes)
        if new_date != earning.received_on:
            changes["received_on"] = {
                "old": earning.received_on.isoformat(),
                "new": new_date.isoformat(),
            }
            earning.received_on = new_date

    if "type" in data:
        new_type = _normalize_type(data.get("type"))
        if new_type != earning.type:
            changes["type"] = {"old": earning.type, "new": new_type}
            earning.type = new_type

    if "earned_by_user_id" in data:
        raw_target_id = data.get("earned_by_user_id")
        if raw_target_id is None:
            raise ApiError(
                "validation_error",
                "earned_by_user_id cannot be null.",
                400,
            )
        new_earned_by = _resolve_earned_by(current_user, raw_target_id)
        if new_earned_by.id != earning.earned_by_user_id:
            old_role = earning.earned_by.role_label if earning.earned_by else ""
            changes["earned_by"] = {"old": old_role, "new": new_earned_by.role_label}
            earning.earned_by_user_id = new_earned_by.id
            earning.earned_by = new_earned_by

    if changes:
        earned_by_role = earning.earned_by.role_label if earning.earned_by else ""
        record_activity(
            family_id=current_user.family_id,
            actor_id=current_user.id,
            target_user_id=earning.earned_by_user_id,
            earning_id=earning.id,
            action="earning_edited",
            summary=f"{current_user.role_label} edited {earning.source} earning",
            details={
                "source": earning.source,
                "earned_by_role": earned_by_role,
                "changes": changes,
            },
        )
        db.session.commit()

    return {"earning": serialize_earning(earning)}, 200


@earnings_bp.post("/<int:earning_id>/void")
@require_active_family_user
def void_earning(earning_id: int):
    current_user: User = g.current_user
    earning = (
        Earning.query.options(
            selectinload(Earning.earned_by),
            selectinload(Earning.added_by),
        )
        .filter_by(id=earning_id, family_id=current_user.family_id)
        .first()
    )
    if earning is None:
        raise ApiError("not_found", "Earning not found.", 404)

    if (
        earning.added_by_user_id != current_user.id
        and current_user.access_level != "family_head"
    ):
        raise ApiError(
            "forbidden",
            "Only the Family Head or the member who added this earning can void it.",
            403,
        )

    if earning.status == "voided":
        raise ApiError("already_voided", "This earning is already voided.", 400)

    data = get_json_body()
    reason = str(data.get("reason", "")).strip()
    if not reason:
        raise ApiError(
            "validation_error",
            "A void reason is required.",
            400,
        )
    if len(reason) > 200:
        raise ApiError(
            "validation_error",
            "Void reason must be 200 characters or fewer.",
            400,
        )

    earning.status = "voided"
    earning.void_reason = reason

    earned_by_role = earning.earned_by.role_label if earning.earned_by else ""
    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        target_user_id=earning.earned_by_user_id,
        earning_id=earning.id,
        action="earning_voided",
        summary=f"{current_user.role_label} voided {earning.source} earning",
        details={
            "source": earning.source,
            "amount": earning.amount,
            "reason": reason,
            "earned_by_role": earned_by_role,
        },
    )
    db.session.commit()

    return {"earning": serialize_earning(earning)}, 200
