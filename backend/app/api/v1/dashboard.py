from collections import defaultdict
from datetime import datetime, timedelta, timezone

from flask import Blueprint, g, request
from sqlalchemy.orm import selectinload

from ...errors import ApiError
from ...models import (
    ActivityLog,
    Clearing,
    Earning,
    Expense,
    User,
    compute_expense_status,
    utc_now,
)
from ...security import ensure_utc, require_active_family_user
from ...serializers import serialize_activity
from ...utils import to_utc_iso

dashboard_bp = Blueprint("dashboard", __name__, url_prefix="/dashboard")


@dashboard_bp.get("")
@require_active_family_user
def get_dashboard():
    current_user: User = g.current_user
    family_id = current_user.family_id

    tz_offset_raw = request.args.get("tz_offset_minutes", "0").strip()
    try:
        tz_offset_minutes = int(tz_offset_raw)
    except ValueError as exc:
        raise ApiError(
            "validation_error",
            "tz_offset_minutes must be an integer.",
            400,
        ) from exc

    tz = timezone(timedelta(minutes=tz_offset_minutes))
    now_local = utc_now().astimezone(tz)
    current_month_key = now_local.strftime("%Y-%m")

    expenses = (
        Expense.query.options(
            selectinload(Expense.uploaded_by),
            selectinload(Expense.clearings).selectinload(Clearing.cleared_by),
        )
        .filter(Expense.family_id == family_id)
        .order_by(Expense.created_at.desc(), Expense.id.desc())
        .all()
    )

    by_month: dict[str, list[Expense]] = defaultdict(list)
    for exp in expenses:
        local_dt = ensure_utc(exp.created_at).astimezone(tz)
        by_month[local_dt.strftime("%Y-%m")].append(exp)

    earned_by_month: dict[str, int] = defaultdict(int)
    active_earnings = (
        Earning.query.filter(
            Earning.family_id == family_id,
            Earning.status == "active",
        ).all()
    )
    for earn in active_earnings:
        m_key = earn.received_on.strftime("%Y-%m")
        earned_by_month[m_key] += earn.amount
        if m_key not in by_month:
            by_month[m_key] = []

    paid_by_month: dict[str, int] = defaultdict(int)
    all_clearings = Clearing.query.filter(Clearing.family_id == family_id).all()
    for clr in all_clearings:
        m_key = ensure_utc(clr.created_at).astimezone(tz).strftime("%Y-%m")
        paid_by_month[m_key] += clr.amount

    if current_month_key not in by_month:
        by_month[current_month_key] = []

    month_keys = sorted(by_month.keys(), reverse=True)
    # Keep current month first
    if current_month_key in month_keys:
        month_keys.remove(current_month_key)
        month_keys.insert(0, current_month_key)

    months_payload = []
    for key in month_keys:
        month_expenses = by_month[key]
        year, month_num = map(int, key.split("-"))
        label = datetime(year, month_num, 1).strftime("%B %Y")

        total_amount = 0
        cleared_amount = 0
        remaining_amount = 0
        pending_amount = 0

        waiting_items = []
        cleared_items = []

        for exp in month_expenses:
            exp_cleared = exp.cleared_amount
            exp_remaining = exp.amount - exp_cleared
            exp_status = compute_expense_status(exp.amount, exp_cleared)

            total_amount += exp.amount
            cleared_amount += exp_cleared

            if exp_status == "pending":
                pending_amount += exp.amount
            elif exp_status == "partial":
                remaining_amount += exp_remaining

            if exp_status in ("pending", "partial"):
                waiting_items.append(
                    {
                        "id": exp.id,
                        "title": exp.title,
                        "amount": exp.amount,
                        "remaining_amount": exp_remaining,
                        "status": exp_status,
                        "uploaded_by_role": (
                            exp.uploaded_by.role_label if exp.uploaded_by else ""
                        ),
                        "created_at": to_utc_iso(exp.created_at),
                    }
                )
            else:
                latest_clearing = exp.clearings[0] if exp.clearings else None
                cleared_items.append(
                    {
                        "id": exp.id,
                        "title": exp.title,
                        "amount": exp.amount,
                        "cleared_by_role": (
                            latest_clearing.cleared_by.role_label
                            if latest_clearing and latest_clearing.cleared_by
                            else ""
                        ),
                        "cleared_at": (
                            to_utc_iso(latest_clearing.created_at)
                            if latest_clearing
                            else to_utc_iso(exp.created_at)
                        ),
                    }
                )

        percent_cleared = (
            round(cleared_amount * 100 / total_amount) if total_amount > 0 else 0
        )

        # Sort last cleared by cleared_at descending
        cleared_items.sort(key=lambda item: item["cleared_at"] or "", reverse=True)

        month_earned = earned_by_month.get(key, 0)
        month_paid = paid_by_month.get(key, 0)

        months_payload.append(
            {
                "month": key,
                "label": label,
                "is_current": key == current_month_key,
                "expense_count": len(month_expenses),
                "total_amount": total_amount,
                "cleared_amount": cleared_amount,
                "remaining_amount": remaining_amount,
                "pending_amount": pending_amount,
                "percent_cleared": percent_cleared,
                "earned": month_earned,
                "paid": month_paid,
                "left_now": month_earned - month_paid,
                "waiting_items": waiting_items[:2],
                "last_cleared_items": cleared_items[:2],
            }
        )

    recent_logs = (
        ActivityLog.query.options(
            selectinload(ActivityLog.actor),
            selectinload(ActivityLog.target_user),
        )
        .filter(ActivityLog.family_id == family_id)
        .order_by(ActivityLog.created_at.desc(), ActivityLog.id.desc())
        .limit(5)
        .all()
    )

    return {
        "months": months_payload,
        "recent_activity": [serialize_activity(log) for log in recent_logs],
    }, 200
