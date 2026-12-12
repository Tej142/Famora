from datetime import date, datetime, timezone

from .extensions import db
from .models import ActivityLog, Clearing, Earning, Expense, Family, User
from .security import hash_password


def _utc(year: int, month: int, day: int, hour: int = 10, minute: int = 0) -> datetime:
    return datetime(year, month, day, hour, minute, tzinfo=timezone.utc)


def seed_development_data() -> dict[str, str]:
    """Populate realistic sample families for local development only."""
    if Family.query.filter_by(code="K7Q2-9XMD-4PWT").first() is not None:
        return {"status": "already_seeded"}

    dev_pw = hash_password("Password123!")

    # Family 1: Sharma Family (matches UI reference mockups)
    sharma = Family(
        name="Sharma Family",
        code="K7Q2-9XMD-4PWT",
        is_active=True,
        created_at=_utc(2026, 9, 12, 8, 0),
    )
    db.session.add(sharma)
    db.session.flush()

    ramesh = User(
        family_id=sharma.id,
        name="Ramesh",
        email="ramesh@sharma.dev",
        password_hash=dev_pw,
        role_label="Father",
        access_level="family_head",
        can_clear=True,
        status="active",
        created_at=_utc(2026, 9, 12, 8, 5),
        joined_at=_utc(2026, 9, 12, 8, 5),
    )
    lakshmi = User(
        family_id=sharma.id,
        name="Lakshmi",
        email="lakshmi@sharma.dev",
        password_hash=dev_pw,
        role_label="Mother",
        access_level="member",
        can_clear=True,
        status="active",
        created_at=_utc(2026, 9, 12, 8, 10),
        joined_at=_utc(2026, 9, 12, 8, 10),
    )
    karthik = User(
        family_id=sharma.id,
        name="Karthik",
        email="karthik@sharma.dev",
        password_hash=dev_pw,
        role_label="Brother",
        access_level="member",
        can_clear=False,
        status="active",
        created_at=_utc(2026, 10, 3, 9, 0),
        joined_at=_utc(2026, 10, 3, 9, 30),
    )
    divya = User(
        family_id=sharma.id,
        name="Divya",
        email="divya@sharma.dev",
        password_hash=dev_pw,
        role_label="Sister",
        access_level="member",
        can_clear=False,
        status="active",
        created_at=_utc(2026, 12, 7, 13, 0),
        joined_at=_utc(2026, 12, 7, 13, 40),
    )
    ravi = User(
        family_id=sharma.id,
        name="Ravi",
        email="ravi@sharma.dev",
        password_hash=dev_pw,
        role_label="Uncle",
        access_level="member",
        can_clear=False,
        status="pending",
        created_at=_utc(2026, 12, 11, 4, 45),
    )
    anika = User(
        family_id=sharma.id,
        name="Anika",
        email="anika@sharma.dev",
        password_hash=dev_pw,
        role_label="Cousin",
        access_level="member",
        can_clear=False,
        status="pending",
        created_at=_utc(2026, 12, 10, 11, 0),
    )
    db.session.add_all([ramesh, lakshmi, karthik, divya, ravi, anika])
    db.session.flush()

    def add_expense(
        family: Family,
        uploader: User,
        title: str,
        description: str,
        amount: int,
        category: str | None,
        created_at: datetime,
        clearings_spec: list[tuple[User, int, datetime]] | None = None,
    ) -> Expense:
        exp = Expense(
            family_id=family.id,
            uploaded_by_id=uploader.id,
            title=title,
            description=description,
            amount=amount,
            category=category,
            created_at=created_at,
            updated_at=created_at,
        )
        db.session.add(exp)
        db.session.flush()

        db.session.add(
            ActivityLog(
                family_id=family.id,
                actor_id=uploader.id,
                expense_id=exp.id,
                action="expense_uploaded",
                summary=f'{uploader.role_label} uploaded "{exp.title}"',
                details={
                    "title": exp.title,
                    "description": exp.description,
                    "amount": exp.amount,
                    "category": exp.category,
                    "uploaded_by_role": uploader.role_label,
                },
                created_at=created_at,
            )
        )

        running_cleared = 0
        for clearer, c_amt, c_dt in clearings_spec or []:
            running_cleared += c_amt
            remaining = exp.amount - running_cleared
            is_full = remaining == 0
            db.session.add(
                Clearing(
                    family_id=family.id,
                    expense_id=exp.id,
                    cleared_by_id=clearer.id,
                    amount=c_amt,
                    created_at=c_dt,
                )
            )
            db.session.add(
                ActivityLog(
                    family_id=family.id,
                    actor_id=clearer.id,
                    expense_id=exp.id,
                    action=(
                        "expense_cleared_full"
                        if is_full
                        else "expense_cleared_partial"
                    ),
                    summary=(
                        f'{clearer.role_label} cleared "{exp.title}"'
                        if is_full
                        else f'{clearer.role_label} cleared part of "{exp.title}"'
                    ),
                    details={
                        "title": exp.title,
                        "amount": c_amt,
                        "total_amount": exp.amount,
                        "cleared_amount": running_cleared,
                        "remaining_amount": remaining,
                        "uploaded_by_role": uploader.role_label,
                    },
                    created_at=c_dt,
                )
            )
        return exp

    # December 2026 (Sharma Family)
    add_expense(
        sharma,
        karthik,
        "School books",
        "Notebooks and textbooks for the new semester",
        1200,
        "Education",
        _utc(2026, 12, 10, 12, 35),
        [(ramesh, 1200, _utc(2026, 12, 11, 10, 50))],
    )
    add_expense(
        sharma,
        lakshmi,
        "Internet bill",
        "Monthly broadband plan renewal",
        999,
        "Utilities",
        _utc(2026, 12, 9, 2, 50),
    )
    add_expense(
        sharma,
        lakshmi,
        "Electricity bill",
        "November bill for the main meter",
        2450,
        "Utilities",
        _utc(2026, 12, 8, 15, 10),
        [(lakshmi, 2450, _utc(2026, 12, 9, 3, 45))],
    )
    add_expense(
        sharma,
        ramesh,
        "Groceries",
        "Weekly vegetables, rice and dairy",
        3400,
        "Groceries",
        _utc(2026, 12, 7, 12, 0),
        [(ramesh, 2000, _utc(2026, 12, 7, 14, 0))],
    )
    meds = add_expense(
        sharma,
        divya,
        "Medicines",
        "Monthly refill for the grandparents",
        1850,
        "Health",
        _utc(2026, 12, 6, 9, 0),
        [(ramesh, 1850, _utc(2026, 12, 6, 12, 0))],
    )
    db.session.add(
        ActivityLog(
            family_id=sharma.id,
            actor_id=divya.id,
            expense_id=meds.id,
            action="expense_edited",
            summary='Sister edited "Medicines"',
            details={
                "title": "Medicines",
                "changes": {"amount": {"old": 1650, "new": 1850}},
            },
            created_at=_utc(2026, 12, 11, 5, 0),
        )
    )
    add_expense(
        sharma,
        karthik,
        "Bike service",
        "Oil change and brake pad replacement",
        2300,
        "Transport",
        _utc(2026, 12, 5, 11, 30),
    )
    add_expense(
        sharma,
        lakshmi,
        "Water cans",
        "Drinking water cans for the month",
        600,
        "Utilities",
        _utc(2026, 12, 4, 8, 0),
        [(lakshmi, 600, _utc(2026, 12, 4, 9, 0))],
    )
    add_expense(
        sharma,
        ramesh,
        "Gas cylinder",
        "LPG refill",
        1150,
        "Utilities",
        _utc(2026, 12, 3, 10, 0),
        [(ramesh, 1150, _utc(2026, 12, 3, 12, 0))],
    )
    add_expense(
        sharma,
        ramesh,
        "Tuition fee",
        "Sister's monthly tuition fee for December",
        4500,
        "Education",
        _utc(2026, 12, 1, 9, 0),
        [(ramesh, 2000, _utc(2026, 12, 10, 8, 45))],
    )
    # Additional Dec 2026 items so totals match 14 expenses / ₹25,000
    add_expense(
        sharma,
        lakshmi,
        "Milk subscription",
        "Morning milk delivery",
        1551,
        "Groceries",
        _utc(2026, 12, 1, 7, 30),
        [(lakshmi, 1551, _utc(2026, 12, 1, 8, 0))],
    )
    add_expense(
        sharma,
        ramesh,
        "House help",
        "Monthly domestic help",
        3000,
        "Household",
        _utc(2026, 12, 1, 6, 30),
        [(ramesh, 3000, _utc(2026, 12, 2, 7, 0))],
    )
    add_expense(
        sharma,
        divya,
        "Stationery",
        "Pens, folders and printer paper",
        700,
        "Education",
        _utc(2026, 12, 1, 5, 30),
    )
    add_expense(
        sharma,
        karthik,
        "Metro card",
        "Monthly metro top-up",
        800,
        "Transport",
        _utc(2026, 12, 1, 5, 0),
        [(ramesh, 800, _utc(2026, 12, 2, 8, 0))],
    )
    add_expense(
        sharma,
        lakshmi,
        "Fruits & snacks",
        "Fresh seasonal fruits",
        500,
        "Groceries",
        _utc(2026, 12, 1, 4, 30),
        [(lakshmi, 500, _utc(2026, 12, 2, 9, 0))],
    )

    # November 2026 (Sharma Family)
    add_expense(
        sharma,
        ramesh,
        "Gas cylinder",
        "November LPG cylinder refill",
        1150,
        "Utilities",
        _utc(2026, 11, 25, 10, 0),
        [(ramesh, 1150, _utc(2026, 11, 28, 11, 0))],
    )
    add_expense(
        sharma,
        lakshmi,
        "Monthly provisions",
        "Rice, oil, pulses and spices",
        12500,
        "Groceries",
        _utc(2026, 11, 10, 9, 0),
        [(lakshmi, 10000, _utc(2026, 11, 12, 10, 0))],
    )
    add_expense(
        sharma,
        ramesh,
        "Property maintenance",
        "Society monthly maintenance",
        8350,
        "Household",
        _utc(2026, 11, 5, 9, 0),
        [(ramesh, 8350, _utc(2026, 11, 6, 10, 0))],
    )

    # October 2026 (Sharma Family - 100% cleared)
    add_expense(
        sharma,
        lakshmi,
        "Festival shopping",
        "Clothes and sweets for Diwali",
        6400,
        "Shopping",
        _utc(2026, 10, 28, 12, 0),
        [(lakshmi, 6400, _utc(2026, 10, 30, 14, 0))],
    )
    add_expense(
        sharma,
        ramesh,
        "Home painting",
        "Living room touch-up",
        11800,
        "Household",
        _utc(2026, 10, 14, 10, 0),
        [(ramesh, 11800, _utc(2026, 10, 18, 15, 0))],
    )

    # Member join activity entries
    db.session.add_all(
        [
            ActivityLog(
                family_id=sharma.id,
                actor_id=ramesh.id,
                target_user_id=divya.id,
                action="member_approved",
                summary="Father approved Sister's join request",
                details={"target_name": "Divya", "target_role": "Sister"},
                created_at=_utc(2026, 12, 7, 13, 40),
            ),
            ActivityLog(
                family_id=sharma.id,
                actor_id=ravi.id,
                target_user_id=ravi.id,
                action="join_requested",
                summary="Ravi requested to join as Uncle",
                details={"user_name": "Ravi", "role_label": "Uncle"},
                created_at=_utc(2026, 12, 11, 4, 45),
            ),
            ActivityLog(
                family_id=sharma.id,
                actor_id=anika.id,
                target_user_id=anika.id,
                action="join_requested",
                summary="Anika requested to join as Cousin",
                details={"user_name": "Anika", "role_label": "Cousin"},
                created_at=_utc(2026, 12, 10, 11, 0),
            ),
        ]
    )

    # Family 2: Patel Family (demonstrates strict multi-family isolation)
    patel = Family(
        name="Patel Family",
        code="M4N8-2PQR-7VXY",
        is_active=True,
        created_at=_utc(2026, 10, 1, 8, 0),
    )
    db.session.add(patel)
    db.session.flush()

    amit = User(
        family_id=patel.id,
        name="Amit",
        email="amit@patel.dev",
        password_hash=dev_pw,
        role_label="Father",
        access_level="family_head",
        can_clear=True,
        status="active",
        created_at=_utc(2026, 10, 1, 8, 15),
        joined_at=_utc(2026, 10, 1, 8, 15),
    )
    priya = User(
        family_id=patel.id,
        name="Priya",
        email="priya@patel.dev",
        password_hash=dev_pw,
        role_label="Mother",
        access_level="member",
        can_clear=False,
        status="active",
        created_at=_utc(2026, 10, 2, 9, 0),
        joined_at=_utc(2026, 10, 2, 9, 10),
    )
    db.session.add_all([amit, priya])
    db.session.flush()

    add_expense(
        patel,
        priya,
        "School bus fee",
        "Quarterly bus transport",
        4200,
        "Education",
        _utc(2026, 12, 9, 10, 0),
    )

    def add_earning(
        family: Family,
        earned_by: User,
        added_by: User,
        source: str,
        note: str,
        amount: int,
        received_on: date,
        earning_type: str,
        created_at: datetime,
        *,
        void_reason: str | None = None,
        void_at: datetime | None = None,
    ) -> Earning:
        earn = Earning(
            family_id=family.id,
            earned_by_user_id=earned_by.id,
            added_by_user_id=added_by.id,
            source=source,
            note=note,
            amount=amount,
            received_on=received_on,
            type=earning_type,
            status="voided" if void_reason else "active",
            void_reason=void_reason,
            created_at=created_at,
            updated_at=void_at or created_at,
        )
        db.session.add(earn)
        db.session.flush()

        db.session.add(
            ActivityLog(
                family_id=family.id,
                actor_id=added_by.id,
                target_user_id=earned_by.id,
                earning_id=earn.id,
                action="earning_added",
                summary=(
                    f"{added_by.role_label} added {source} earning"
                    if added_by.id == earned_by.id
                    else f"{added_by.role_label} added {source} earning for {earned_by.role_label}"
                ),
                details={
                    "source": source,
                    "note": note,
                    "amount": amount,
                    "received_on": received_on.isoformat(),
                    "type": earning_type,
                    "earned_by_role": earned_by.role_label,
                    "added_by_role": added_by.role_label,
                },
                created_at=created_at,
            )
        )

        if void_reason:
            db.session.add(
                ActivityLog(
                    family_id=family.id,
                    actor_id=added_by.id,
                    target_user_id=earned_by.id,
                    earning_id=earn.id,
                    action="earning_voided",
                    summary=f"{added_by.role_label} voided {source} earning",
                    details={
                        "source": source,
                        "amount": amount,
                        "reason": void_reason,
                        "earned_by_role": earned_by.role_label,
                    },
                    created_at=void_at or created_at,
                )
            )
        return earn

    # Sharma Family earnings (Dec 2026 matches Earnings.png mockup: ₹78,500)
    add_earning(
        sharma,
        karthik,
        karthik,
        "Freelance",
        "Logo design project payment",
        2500,
        date(2026, 12, 8),
        "one_time",
        _utc(2026, 12, 8, 11, 0),
    )
    add_earning(
        sharma,
        divya,
        divya,
        "Gift",
        "Birthday gift from grandparents",
        2000,
        date(2026, 12, 6),
        "one_time",
        _utc(2026, 12, 6, 14, 0),
    )
    add_earning(
        sharma,
        ramesh,
        ramesh,
        "Rent",
        "House rent from tenant",
        5000,
        date(2026, 12, 3),
        "monthly",
        _utc(2026, 12, 3, 9, 30),
    )
    add_earning(
        sharma,
        lakshmi,
        lakshmi,
        "Salary",
        "School salary, December",
        24000,
        date(2026, 12, 1),
        "monthly",
        _utc(2026, 12, 1, 10, 15),
    )
    add_earning(
        sharma,
        ramesh,
        ramesh,
        "Salary",
        "December salary",
        45000,
        date(2026, 12, 1),
        "monthly",
        _utc(2026, 12, 1, 9, 0),
    )
    # One voided sample earning (excluded from totals, visible in log)
    add_earning(
        sharma,
        ramesh,
        ramesh,
        "Other",
        "Duplicate cashback entry",
        1500,
        date(2026, 12, 2),
        "one_time",
        _utc(2026, 12, 2, 12, 0),
        void_reason="Entered twice by mistake",
        void_at=_utc(2026, 12, 2, 12, 10),
    )

    # November 2026 (₹73,500)
    add_earning(sharma, ramesh, ramesh, "Salary", "November salary", 45000, date(2026, 11, 1), "monthly", _utc(2026, 11, 1, 9, 0))
    add_earning(sharma, lakshmi, lakshmi, "Salary", "School salary, November", 23500, date(2026, 11, 1), "monthly", _utc(2026, 11, 1, 10, 0))
    add_earning(sharma, ramesh, ramesh, "Rent", "House rent from tenant", 5000, date(2026, 11, 3), "monthly", _utc(2026, 11, 3, 9, 30))

    # October 2026 (₹76,000)
    add_earning(sharma, ramesh, ramesh, "Salary", "October salary", 45000, date(2026, 10, 1), "monthly", _utc(2026, 10, 1, 9, 0))
    add_earning(sharma, lakshmi, lakshmi, "Salary", "School salary, October", 23500, date(2026, 10, 1), "monthly", _utc(2026, 10, 1, 10, 0))
    add_earning(sharma, ramesh, ramesh, "Rent", "House rent from tenant", 5000, date(2026, 10, 3), "monthly", _utc(2026, 10, 3, 9, 30))
    add_earning(sharma, karthik, karthik, "Freelance", "Festival poster design", 2500, date(2026, 10, 18), "one_time", _utc(2026, 10, 18, 16, 0))

    # July - September 2026 (for 6-month chart)
    add_earning(sharma, ramesh, ramesh, "Salary", "September salary", 45000, date(2026, 9, 1), "monthly", _utc(2026, 9, 1, 9, 0))
    add_earning(sharma, lakshmi, lakshmi, "Salary", "School salary, September", 24000, date(2026, 9, 1), "monthly", _utc(2026, 9, 1, 10, 0))
    add_earning(sharma, ramesh, ramesh, "Salary", "August salary", 45000, date(2026, 8, 1), "monthly", _utc(2026, 8, 1, 9, 0))
    add_earning(sharma, lakshmi, lakshmi, "Salary", "School salary, August", 24000, date(2026, 8, 1), "monthly", _utc(2026, 8, 1, 10, 0))
    add_earning(sharma, ramesh, ramesh, "Rent", "House rent from tenant", 5000, date(2026, 8, 3), "monthly", _utc(2026, 8, 3, 9, 30))
    add_earning(sharma, ramesh, ramesh, "Salary", "July salary", 45000, date(2026, 7, 1), "monthly", _utc(2026, 7, 1, 9, 0))
    add_earning(sharma, lakshmi, lakshmi, "Salary", "School salary, July", 24000, date(2026, 7, 1), "monthly", _utc(2026, 7, 1, 10, 0))

    # Patel Family sample earnings
    add_earning(
        patel,
        amit,
        amit,
        "Business",
        "Monthly store profit",
        62000,
        date(2026, 12, 4),
        "monthly",
        _utc(2026, 12, 4, 11, 0),
    )

    db.session.commit()
    return {
        "status": "seeded",
        "sharma_code": sharma.code,
        "patel_code": patel.code,
    }
