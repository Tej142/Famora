from .models import ActivityLog, Clearing, Earning, Expense, Family, User, compute_expense_status
from .utils import to_utc_iso


def serialize_user(user: User, *, include_family_name: bool = False) -> dict:
    data = {
        "id": user.id,
        "family_id": user.family_id,
        "name": user.name,
        "email": user.email,
        "role_label": user.role_label,
        "access_level": user.access_level,
        "can_clear": user.can_clear,
        "status": user.status,
        "created_at": to_utc_iso(user.created_at),
        "joined_at": to_utc_iso(user.joined_at),
    }
    if include_family_name:
        data["family_name"] = user.family.name if user.family else None
    return data


def serialize_family(
    family: Family,
    *,
    active_member_count: int | None = None,
    pending_request_count: int | None = None,
) -> dict:
    data = {
        "id": family.id,
        "name": family.name,
        "code": family.code,
        "is_active": family.is_active,
        "created_at": to_utc_iso(family.created_at),
        "deactivated_at": to_utc_iso(family.deactivated_at),
    }
    if active_member_count is not None:
        data["active_member_count"] = active_member_count
    if pending_request_count is not None:
        data["pending_request_count"] = pending_request_count
    return data


def serialize_clearing(clearing: Clearing) -> dict:
    return {
        "id": clearing.id,
        "expense_id": clearing.expense_id,
        "amount": clearing.amount,
        "note": clearing.note,
        "cleared_by": {
            "id": clearing.cleared_by.id,
            "name": clearing.cleared_by.name,
            "role_label": clearing.cleared_by.role_label,
        }
        if clearing.cleared_by
        else None,
        "created_at": to_utc_iso(clearing.created_at),
    }


def serialize_expense(
    expense: Expense,
    *,
    cleared_amount: int | None = None,
    include_clearings: bool = False,
) -> dict:
    cleared = expense.cleared_amount if cleared_amount is None else int(cleared_amount)
    remaining = expense.amount - cleared
    status = compute_expense_status(expense.amount, cleared)
    data = {
        "id": expense.id,
        "family_id": expense.family_id,
        "title": expense.title,
        "description": expense.description,
        "amount": expense.amount,
        "cleared_amount": cleared,
        "remaining_amount": remaining,
        "status": status,
        "category": expense.category,
        "uploaded_by_id": expense.uploaded_by_id,
        "uploaded_by_name": expense.uploaded_by.name if expense.uploaded_by else "",
        "uploaded_by_role": expense.uploaded_by.role_label if expense.uploaded_by else "",
        "created_at": to_utc_iso(expense.created_at),
        "updated_at": to_utc_iso(expense.updated_at),
    }
    if include_clearings:
        data["clearings"] = [serialize_clearing(c) for c in expense.clearings]
    return data


def serialize_earning(earning: Earning) -> dict:
    return {
        "id": earning.id,
        "family_id": earning.family_id,
        "earned_by_user_id": earning.earned_by_user_id,
        "earned_by_name": earning.earned_by.name if earning.earned_by else "",
        "earned_by_role": earning.earned_by.role_label if earning.earned_by else "",
        "added_by_user_id": earning.added_by_user_id,
        "added_by_name": earning.added_by.name if earning.added_by else "",
        "added_by_role": earning.added_by.role_label if earning.added_by else "",
        "source": earning.source,
        "note": earning.note,
        "amount": earning.amount,
        "received_on": earning.received_on.isoformat(),
        "type": earning.type,
        "status": earning.status,
        "void_reason": earning.void_reason,
        "created_at": to_utc_iso(earning.created_at),
        "updated_at": to_utc_iso(earning.updated_at),
    }


def serialize_activity(entry: ActivityLog) -> dict:
    return {
        "id": entry.id,
        "family_id": entry.family_id,
        "action": entry.action,
        "summary": entry.summary,
        "details": entry.details or {},
        "expense_id": entry.expense_id,
        "earning_id": entry.earning_id,
        "actor": {
            "id": entry.actor.id,
            "name": entry.actor.name,
            "role_label": entry.actor.role_label,
        }
        if entry.actor
        else None,
        "target_user": {
            "id": entry.target_user.id,
            "name": entry.target_user.name,
            "role_label": entry.target_user.role_label,
        }
        if entry.target_user
        else None,
        "created_at": to_utc_iso(entry.created_at),
    }
