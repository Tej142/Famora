import secrets
from datetime import datetime, timezone

from .extensions import db

# Unambiguous uppercase alphanumeric alphabet (excludes 0/O, 1/I/L)
CODE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"

FAMILY_ROLES = (
    "Father",
    "Mother",
    "Brother",
    "Sister",
    "Son",
    "Daughter",
    "Grandfather",
    "Grandmother",
    "Uncle",
    "Aunt",
    "Cousin",
    "Other",
)

ACCESS_LEVELS = ("super_admin", "family_head", "member")
USER_STATUSES = ("pending", "active", "rejected", "removed", "suspended")
EARNING_SOURCES = ("Salary", "Business", "Freelance", "Rent", "Gift", "Other")
EARNING_TYPES = ("one_time", "monthly")
EARNING_STATUSES = ("active", "voided")


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def generate_family_code() -> str:
    """Generate a random XXXX-XXXX-XXXX family code using the secrets module."""
    chars = [secrets.choice(CODE_ALPHABET) for _ in range(12)]
    return f"{''.join(chars[0:4])}-{''.join(chars[4:8])}-{''.join(chars[8:12])}"


class Family(db.Model):
    __tablename__ = "families"

    id = db.Column(db.Integer, primary_key=True)
    name = db.Column(db.String(100), nullable=False)
    code = db.Column(db.String(14), unique=True, nullable=False, index=True)
    is_active = db.Column(db.Boolean, nullable=False, default=True)
    created_by_id = db.Column(
        db.Integer, db.ForeignKey("users.id", use_alter=True, name="fk_families_created_by"), nullable=True
    )
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=utc_now)
    deactivated_at = db.Column(db.DateTime(timezone=True), nullable=True)

    members = db.relationship(
        "User",
        back_populates="family",
        foreign_keys="User.family_id",
        lazy="dynamic",
    )


class User(db.Model):
    __tablename__ = "users"
    __table_args__ = (
        db.Index(
            "uq_users_non_admin_email",
            "email",
            unique=True,
            postgresql_where=db.text("access_level != 'super_admin'"),
            sqlite_where=db.text("access_level != 'super_admin'"),
        ),
        db.Index(
            "uq_users_super_admin_email",
            "email",
            unique=True,
            postgresql_where=db.text("access_level = 'super_admin'"),
            sqlite_where=db.text("access_level = 'super_admin'"),
        ),
    )

    id = db.Column(db.Integer, primary_key=True)
    family_id = db.Column(
        db.Integer, db.ForeignKey("families.id"), nullable=True, index=True
    )
    name = db.Column(db.String(100), nullable=False)
    email = db.Column(db.String(255), nullable=False, index=True)
    password_hash = db.Column(db.String(255), nullable=False)
    role_label = db.Column(db.String(32), nullable=False)
    access_level = db.Column(db.String(20), nullable=False, default="member")
    can_clear = db.Column(db.Boolean, nullable=False, default=False)
    email_verified = db.Column(
        db.Boolean, nullable=False, default=True, server_default=db.true()
    )
    status = db.Column(db.String(20), nullable=False, default="pending", index=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=utc_now)
    joined_at = db.Column(db.DateTime(timezone=True), nullable=True)
    updated_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )

    family = db.relationship(
        "Family",
        back_populates="members",
        foreign_keys=[family_id],
    )
    refresh_tokens = db.relationship(
        "RefreshToken",
        back_populates="user",
        cascade="all, delete-orphan",
        lazy="dynamic",
    )
    device_tokens = db.relationship(
        "DeviceToken",
        back_populates="user",
        cascade="all, delete-orphan",
        lazy="dynamic",
    )


class EmailChallenge(db.Model):
    __tablename__ = "email_challenges"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=True, index=True
    )
    email = db.Column(db.String(255), nullable=False, index=True)
    purpose = db.Column(db.String(32), nullable=False, index=True)
    code_hash = db.Column(db.String(64), nullable=False, index=True)
    payload_json = db.Column(db.JSON, nullable=True)
    attempts = db.Column(db.Integer, nullable=False, default=0)
    expires_at = db.Column(db.DateTime(timezone=True), nullable=False)
    used_at = db.Column(db.DateTime(timezone=True), nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=utc_now)

    user = db.relationship("User", foreign_keys=[user_id])


class RefreshToken(db.Model):
    __tablename__ = "refresh_tokens"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    token_hash = db.Column(db.String(64), unique=True, nullable=False, index=True)
    expires_at = db.Column(db.DateTime(timezone=True), nullable=False)
    revoked_at = db.Column(db.DateTime(timezone=True), nullable=True)
    replaced_by_id = db.Column(db.Integer, nullable=True)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=utc_now)

    user = db.relationship("User", back_populates="refresh_tokens")


class DeviceToken(db.Model):
    __tablename__ = "device_tokens"

    id = db.Column(db.Integer, primary_key=True)
    user_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    token = db.Column(db.String(255), unique=True, nullable=False)
    platform = db.Column(db.String(20), nullable=False)
    created_at = db.Column(db.DateTime(timezone=True), nullable=False, default=utc_now)

    user = db.relationship("User", back_populates="device_tokens")


class Expense(db.Model):
    __tablename__ = "expenses"
    __table_args__ = (
        db.CheckConstraint("amount > 0", name="ck_expenses_amount_positive"),
    )

    id = db.Column(db.Integer, primary_key=True)
    family_id = db.Column(
        db.Integer, db.ForeignKey("families.id"), nullable=False, index=True
    )
    uploaded_by_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    title = db.Column(db.String(120), nullable=False)
    description = db.Column(db.String(100), nullable=False, default="")
    amount = db.Column(db.Integer, nullable=False)
    category = db.Column(db.String(50), nullable=True)
    created_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, index=True
    )
    updated_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )

    family = db.relationship("Family", foreign_keys=[family_id])
    uploaded_by = db.relationship("User", foreign_keys=[uploaded_by_id])
    clearings = db.relationship(
        "Clearing",
        back_populates="expense",
        order_by="Clearing.created_at.desc(), Clearing.id.desc()",
        lazy="select",
    )

    @property
    def cleared_amount(self) -> int:
        return sum(c.amount for c in self.clearings)

    @property
    def remaining_amount(self) -> int:
        return self.amount - self.cleared_amount

    @property
    def status(self) -> str:
        return compute_expense_status(self.amount, self.cleared_amount)


def compute_expense_status(amount: int, cleared_amount: int) -> str:
    """Compute expense status dynamically from integer amounts (never stored)."""
    if cleared_amount <= 0:
        return "pending"
    if cleared_amount >= amount:
        return "cleared"
    return "partial"


class Clearing(db.Model):
    __tablename__ = "clearings"
    __table_args__ = (
        db.CheckConstraint("amount > 0", name="ck_clearings_amount_positive"),
    )

    id = db.Column(db.Integer, primary_key=True)
    family_id = db.Column(
        db.Integer, db.ForeignKey("families.id"), nullable=False, index=True
    )
    expense_id = db.Column(
        db.Integer, db.ForeignKey("expenses.id"), nullable=False, index=True
    )
    cleared_by_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    amount = db.Column(db.Integer, nullable=False)
    note = db.Column(db.String(200), nullable=True)
    created_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, index=True
    )

    expense = db.relationship("Expense", back_populates="clearings")
    cleared_by = db.relationship("User", foreign_keys=[cleared_by_id])


class Earning(db.Model):
    __tablename__ = "earnings"
    __table_args__ = (
        db.CheckConstraint("amount > 0", name="ck_earnings_amount_positive"),
    )

    id = db.Column(db.Integer, primary_key=True)
    family_id = db.Column(
        db.Integer, db.ForeignKey("families.id"), nullable=False, index=True
    )
    earned_by_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    added_by_user_id = db.Column(
        db.Integer, db.ForeignKey("users.id"), nullable=False, index=True
    )
    source = db.Column(db.String(32), nullable=False)
    note = db.Column(db.String(100), nullable=False, default="")
    amount = db.Column(db.Integer, nullable=False)
    received_on = db.Column(db.Date, nullable=False, index=True)
    type = db.Column(db.String(20), nullable=False, default="one_time")
    status = db.Column(db.String(20), nullable=False, default="active", index=True)
    void_reason = db.Column(db.String(200), nullable=True)
    created_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, index=True
    )
    updated_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )

    family = db.relationship("Family", foreign_keys=[family_id])
    earned_by = db.relationship("User", foreign_keys=[earned_by_user_id])
    added_by = db.relationship("User", foreign_keys=[added_by_user_id])


class ActivityLog(db.Model):
    __tablename__ = "activity_log"

    id = db.Column(db.Integer, primary_key=True)
    family_id = db.Column(
        db.Integer, db.ForeignKey("families.id"), nullable=False, index=True
    )
    actor_id = db.Column(db.Integer, db.ForeignKey("users.id"), nullable=True)
    target_user_id = db.Column(db.Integer, db.ForeignKey("users.id"), nullable=True)
    expense_id = db.Column(
        db.Integer,
        db.ForeignKey("expenses.id", name="fk_activity_log_expense_id"),
        nullable=True,
        index=True,
    )
    earning_id = db.Column(
        db.Integer,
        db.ForeignKey("earnings.id", name="fk_activity_log_earning_id"),
        nullable=True,
        index=True,
    )
    action = db.Column(db.String(40), nullable=False, index=True)
    summary = db.Column(db.String(255), nullable=False)
    details = db.Column(db.JSON, nullable=True)
    created_at = db.Column(
        db.DateTime(timezone=True), nullable=False, default=utc_now, index=True
    )

    actor = db.relationship("User", foreign_keys=[actor_id])
    target_user = db.relationship("User", foreign_keys=[target_user_id])
