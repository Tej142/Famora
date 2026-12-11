from flask import Blueprint, g

from ...errors import ApiError
from ...extensions import db
from ...models import Clearing, Expense, User
from ...security import require_active_family_user
from ...serializers import serialize_clearing, serialize_expense
from ...utils import get_json_body, record_activity

clearings_bp = Blueprint("clearings", __name__, url_prefix="/clearings")


@clearings_bp.post("")
@require_active_family_user
def create_clearing():
    current_user: User = g.current_user
    if not current_user.can_clear:
        raise ApiError(
            "forbidden",
            "You do not have permission to clear expenses.",
            403,
        )

    data = get_json_body()
    raw_expense_id = data.get("expense_id")
    if isinstance(raw_expense_id, bool) or not isinstance(raw_expense_id, int):
        raise ApiError("validation_error", "expense_id must be an integer.", 400)

    raw_amount = data.get("amount")
    if isinstance(raw_amount, bool) or not isinstance(raw_amount, int) or raw_amount < 1:
        raise ApiError(
            "validation_error",
            "amount must be a whole integer greater than 0.",
            400,
        )

    raw_note = data.get("note")
    note = str(raw_note).strip() if raw_note is not None else None
    if note == "":
        note = None
    if note is not None and len(note) > 200:
        raise ApiError(
            "validation_error",
            "note must be 200 characters or fewer.",
            400,
        )

    expense = (
        Expense.query.filter_by(
            id=raw_expense_id,
            family_id=current_user.family_id,
        )
        .with_for_update()
        .first()
    )
    if expense is None:
        raise ApiError("not_found", "Expense not found.", 404)

    prev_cleared = expense.cleared_amount
    remaining = expense.amount - prev_cleared
    if remaining <= 0:
        raise ApiError(
            "already_cleared",
            "This expense has already been fully cleared.",
            400,
        )
    if raw_amount > remaining:
        raise ApiError(
            "invalid_clearing_amount",
            f"Clearing amount cannot exceed the remaining amount of ₹{remaining}.",
            400,
        )

    clearing = Clearing(
        family_id=current_user.family_id,
        expense_id=expense.id,
        cleared_by_id=current_user.id,
        amount=raw_amount,
        note=note,
    )
    db.session.add(clearing)
    db.session.flush()

    new_cleared = prev_cleared + raw_amount
    new_remaining = expense.amount - new_cleared
    is_full = new_remaining == 0

    record_activity(
        family_id=current_user.family_id,
        actor_id=current_user.id,
        expense_id=expense.id,
        action="expense_cleared_full" if is_full else "expense_cleared_partial",
        summary=(
            f'{current_user.role_label} cleared "{expense.title}"'
            if is_full
            else f'{current_user.role_label} cleared part of "{expense.title}"'
        ),
        details={
            "title": expense.title,
            "amount": raw_amount,
            "total_amount": expense.amount,
            "cleared_amount": new_cleared,
            "remaining_amount": new_remaining,
            "uploaded_by_role": (
                expense.uploaded_by.role_label if expense.uploaded_by else ""
            ),
            "note": note,
        },
    )
    db.session.commit()

    return (
        {
            "clearing": serialize_clearing(clearing),
            "expense": serialize_expense(
                expense,
                cleared_amount=new_cleared,
                include_clearings=True,
            ),
        },
        201,
    )
