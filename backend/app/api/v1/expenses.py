from datetime import datetime, timedelta, timezone

from flask import Blueprint, g, request
from sqlalchemy import func, or_
from sqlalchemy.orm import selectinload

from ...errors import ApiError
from ...extensions import db
from ...models import Clearing, Expense, User, compute_expense_status
from ...security import require_active_family_user
from ...serializers import serialize_expense
from ...utils import get_json_body, paginate_query, record_activity

expenses_bp = Blueprint("expenses", __name__, url_prefix="/expenses")


def _parse_month_bounds(
    month_str: str, tz_offset_minutes: int = 0
) -> tuple[datetime, datetime]:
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

    tz = timezone(timedelta(minutes=tz_offset_minutes))
    start_local = datetime(year, month, 1, tzinfo=tz)
    if month == 12:
        end_local = datetime(year + 1, 1, 1, tzinfo=tz)
    else:
        end_local = datetime(year, month + 1, 1, tzinfo=tz)
    return start_local.astimezone(timezone.utc), end_local.astimezone(timezone.utc)


def _validate_positive_int(value, field_name: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value < 1:
        raise ApiError(
            "validation_error",
            f"{field_name} must be a whole integer greater than 0.",
            400,
        )
    return value


@expenses_bp.get("")
@require_active_family_user
def list_expenses():
    current_user: User = g.current_user
    family_id = current_user.family_id

    cleared_subq = (
        db.session.query(
            Clearing.expense_id.label("expense_id"),
            func.coalesce(func.sum(Clearing.amount), 0).label("cleared_sum"),
        )
        .filter(Clearing.family_id == family_id)
        .group_by(Clearing.expense_id)
        .subquery()
    )
    cleared_expr = func.coalesce(cleared_subq.c.cleared_sum, 0)

    query = (
        db.session.query(Expense, cleared_expr.label("cleared_sum"))
        .outerjoin(cleared_subq, Expense.id == cleared_subq.c.expense_id)
        .options(selectinload(Expense.uploaded_by))
        .filter(Expense.family_id == family_id)
    )

    q = request.args.get("q", "").strip()
    if q:
        like = f"%{q}%"
        query = query.filter(
            or_(Expense.title.ilike(like), Expense.description.ilike(like))
        )

    tz_offset_raw = request.args.get("tz_offset_minutes", "0").strip()
    try:
        tz_offset_minutes = int(tz_offset_raw)
    except ValueError as exc:
        raise ApiError(
            "validation_error",
            "tz_offset_minutes must be an integer.",
            400,
        ) from exc

    month = request.args.get("month", "").strip()
    if month:
        start, end = _parse_month_bounds(month, tz_offset_minutes)
        query = query.filter(Expense.created_at >= start, Expense.created_at < end)

    member_id_raw = request.args.get("member_id", "").strip()
    if member_id_raw:
        try:
            member_id = int(member_id_raw)
        except ValueError as exc:
            raise ApiError("validation_error", "member_id must be an integer.", 400) from exc
        query = query.filter(Expense.uploaded_by_id == member_id)

    status = request.args.get("status", "").strip().lower()
    if status:
        if status == "pending":
            query = query.filter(cleared_expr <= 0)
        elif status == "partial":
            query = query.filter(cleared_expr > 0, cleared_expr < Expense.amount)
        elif status == "cleared":
            query = query.filter(cleared_expr >= Expense.amount)
        else:
            raise ApiError(
                "validation_error",
                "status must be one of: pending, partial, cleared.",
                400,
            )

    # Compute summary totals for the current filtered query
    summary_subq = query.with_entities(
        Expense.amount.label("amount"),
        cleared_expr.label("cleared_sum"),
    ).subquery()
    totals_row = db.session.query(
        func.count(),
        func.coalesce(func.sum(summary_subq.c.amount), 0),
        func.coalesce(func.sum(summary_subq.c.cleared_sum), 0),
    ).one()
    filtered_count = int(totals_row[0] or 0)
    filtered_total = int(totals_row[1] or 0)
    filtered_cleared = int(totals_row[2] or 0)

    ordered_query = query.order_by(Expense.created_at.desc(), Expense.id.desc())
    pagination = paginate_query(ordered_query, default_per_page=20)

    items = [
        serialize_expense(expense, cleared_amount=int(cleared_sum or 0))
        for expense, cleared_sum in pagination.items
    ]

    # Distinct months available for this family
    month_rows = (
        db.session.query(Expense.created_at)
        .filter(Expense.family_id == family_id)
        .order_by(Expense.created_at.desc())
        .all()
    )
    available_months: list[str] = []
    seen_months: set[str] = set()
    for (dt,) in month_rows:
        key = dt.strftime("%Y-%m")
        if key not in seen_months:
            seen_months.add(key)
            available_months.append(key)

    return {
        "items": items,
        "page": pagination.page,
        "per_page": pagination.per_page,
        "total": pagination.total,
        "pages": pagination.pages,
        "summary": {
            "count": filtered_count,
            "total_amount": filtered_total,
            "cleared_amount": filtered_cleared,
            "remaining_amount": filtered_total - filtered_cleared,
        },
        "available_months": available_months,
    }, 200


@expenses_bp.post("")
@require_active_family_user
def create_expense():
    current_user: User = g.current_user
    data = get_json_body()

    title = str(data.get("title", "")).strip()
    raw_desc = data.get("description", "")
    description = "" if raw_desc is None else str(raw_desc).strip()
    amount = _validate_positive_int(data.get("amount"), "amount")
    raw_category = data.get("category")
    category = str(raw_category).strip() if raw_category is not None else None
    if category == "":
        category = None

    if not title or len(title) > 120:
        raise ApiError(
            "validation_error",
            "Title must be between 1 and 120 characters.",
            400,
        )
    if len(description) > 100:
        raise ApiError(
            "validation_error",
            "Description must be 100 characters or fewer.",
            400,
        )
    if category is not None and len(category) > 50:
        raise ApiError(
            "validation_error",
            "Category must be 50 characters or fewer.",
            400,
        )

    expense = Expense(
        family_id=current_user.family_id,
        uploaded_by_id=current_user.id,
        title=title,
        description=description,
        amount=amount,
        category=category,
    )
    db.session.add(expense)
    db.session.flush()

    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        expense_id=expense.id,
        action="expense_uploaded",
        summary=f'{current_user.role_label} uploaded "{expense.title}"',
        details={
            "title": expense.title,
            "description": expense.description,
            "amount": expense.amount,
            "category": expense.category,
            "uploaded_by_role": current_user.role_label,
        },
    )
    db.session.commit()

    return {"expense": serialize_expense(expense, cleared_amount=0)}, 201


@expenses_bp.get("/<int:expense_id>")
@require_active_family_user
def get_expense_detail(expense_id: int):
    current_user: User = g.current_user
    expense = (
        Expense.query.options(
            selectinload(Expense.uploaded_by),
            selectinload(Expense.clearings).selectinload(Clearing.cleared_by),
        )
        .filter_by(id=expense_id, family_id=current_user.family_id)
        .first()
    )
    if expense is None:
        raise ApiError("not_found", "Expense not found.", 404)

    return {"expense": serialize_expense(expense, include_clearings=True)}, 200


@expenses_bp.patch("/<int:expense_id>")
@require_active_family_user
def edit_expense(expense_id: int):
    current_user: User = g.current_user
    expense = (
        Expense.query.options(selectinload(Expense.clearings))
        .filter_by(id=expense_id, family_id=current_user.family_id)
        .first()
    )
    if expense is None:
        raise ApiError("not_found", "Expense not found.", 404)

    if expense.uploaded_by_id != current_user.id:
        raise ApiError(
            "forbidden",
            "Only the member who uploaded this expense can edit it.",
            403,
        )

    if expense.cleared_amount > 0 or compute_expense_status(
        expense.amount, expense.cleared_amount
    ) != "pending":
        raise ApiError(
            "cannot_edit_cleared_expense",
            "Expenses cannot be edited once any amount has been cleared.",
            400,
        )

    data = get_json_body()
    changes: dict[str, dict] = {}

    if "title" in data:
        new_title = str(data["title"]).strip()
        if not new_title or len(new_title) > 120:
            raise ApiError(
                "validation_error",
                "Title must be between 1 and 120 characters.",
                400,
            )
        if new_title != expense.title:
            changes["title"] = {"old": expense.title, "new": new_title}
            expense.title = new_title

    if "description" in data:
        new_desc = "" if data["description"] is None else str(data["description"]).strip()
        if len(new_desc) > 100:
            raise ApiError(
                "validation_error",
                "Description must be 100 characters or fewer.",
                400,
            )
        if new_desc != expense.description:
            changes["description"] = {"old": expense.description, "new": new_desc}
            expense.description = new_desc

    if "amount" in data:
        new_amount = _validate_positive_int(data["amount"], "amount")
        if new_amount != expense.amount:
            changes["amount"] = {"old": expense.amount, "new": new_amount}
            expense.amount = new_amount

    if "category" in data:
        raw_cat = data["category"]
        new_cat = str(raw_cat).strip() if raw_cat is not None else None
        if new_cat == "":
            new_cat = None
        if new_cat is not None and len(new_cat) > 50:
            raise ApiError(
                "validation_error",
                "Category must be 50 characters or fewer.",
                400,
            )
        if new_cat != expense.category:
            changes["category"] = {"old": expense.category, "new": new_cat}
            expense.category = new_cat

    if changes:
        record_activity(
            family_id=current_user.family_id,
            actor_id=current_user.id,
            expense_id=expense.id,
            action="expense_edited",
            summary=f'{current_user.role_label} edited "{expense.title}"',
            details={
                "title": expense.title,
                "changes": changes,
            },
        )
        db.session.commit()

    return {"expense": serialize_expense(expense, cleared_amount=0)}, 200
