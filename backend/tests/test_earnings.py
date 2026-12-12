from datetime import date, timedelta

from app.models import ActivityLog, Earning

from tests.conftest import auth_headers


def _setup_family(client, super_admin_headers, name: str, prefix: str):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": name},
        headers=super_admin_headers,
    ).get_json()["family"]

    head = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{prefix} Head",
            "email": f"{prefix}_head@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()

    member1 = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{prefix} Member1",
            "email": f"{prefix}_m1@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Mother",
        },
    ).get_json()

    member2 = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{prefix} Member2",
            "email": f"{prefix}_m2@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Brother",
        },
    ).get_json()

    pending = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{prefix} Pending",
            "email": f"{prefix}_pending@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Uncle",
        },
    ).get_json()

    head_headers = auth_headers(head["access_token"])
    client.post(
        f"/api/v1/members/requests/{member1['user']['id']}/approve",
        headers=head_headers,
    )
    client.post(
        f"/api/v1/members/requests/{member2['user']['id']}/approve",
        headers=head_headers,
    )
    client.patch(
        f"/api/v1/admin/users/{head['user']['id']}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )

    return fam, head, member1, member2, pending


def test_earnings_permissions_validation_void_and_audit_log(
    client, super_admin_headers
):
    fam, head, m1, m2, pending = _setup_family(
        client, super_admin_headers, "Sharma Family", "sharma"
    )
    head_h = auth_headers(head["access_token"])
    m1_h = auth_headers(m1["access_token"])
    m2_h = auth_headers(m2["access_token"])
    pending_h = auth_headers(pending["access_token"])

    today_str = date.today().isoformat()
    tomorrow_str = (date.today() + timedelta(days=1)).isoformat()

    # Pending user and Super Admin cannot access any earnings endpoint
    for h in (pending_h, super_admin_headers):
        assert client.get("/api/v1/earnings", headers=h).status_code == 403
        assert client.get("/api/v1/earnings/summary", headers=h).status_code == 403
        assert (
            client.post(
                "/api/v1/earnings",
                json={"source": "Salary", "amount": 1000, "received_on": today_str},
                headers=h,
            ).status_code
            == 403
        )

    # Removed user gets no access
    to_remove = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Temp Member",
            "email": "temp_removed@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Cousin",
        },
    ).get_json()
    client.post(
        f"/api/v1/members/requests/{to_remove['user']['id']}/approve",
        headers=head_h,
    )
    client.post(
        f"/api/v1/members/{to_remove['user']['id']}/remove",
        headers=head_h,
    )
    removed_h = auth_headers(to_remove["access_token"])
    assert client.get("/api/v1/earnings", headers=removed_h).status_code == 403

    logs_before = ActivityLog.query.filter_by(family_id=fam["id"]).count()

    # Invalid amounts & future dates are rejected and leave NO log entry
    for bad_amount in (0, -500, 12.5, "1000", True):
        bad_res = client.post(
            "/api/v1/earnings",
            json={
                "source": "Salary",
                "amount": bad_amount,
                "received_on": today_str,
                "type": "monthly",
            },
            headers=m1_h,
        )
        assert bad_res.status_code == 400
    assert (
        client.post(
            "/api/v1/earnings",
            json={
                "source": "Salary",
                "amount": 5000,
                "received_on": tomorrow_str,
                "type": "monthly",
            },
            headers=m1_h,
        ).status_code
        == 400
    )
    # Regular member cannot add on behalf of another member
    assert (
        client.post(
            "/api/v1/earnings",
            json={
                "source": "Gift",
                "amount": 2000,
                "received_on": today_str,
                "earned_by_user_id": m2["user"]["id"],
            },
            headers=m1_h,
        ).status_code
        == 403
    )
    assert Earning.query.filter_by(family_id=fam["id"]).count() == 0
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before

    # Member adds own earning -> succeeds & writes 1 earning_added log entry
    create_m1 = client.post(
        "/api/v1/earnings",
        json={
            "source": "Salary",
            "note": "School salary",
            "amount": 24000,
            "received_on": today_str,
            "type": "monthly",
        },
        headers=m1_h,
    )
    assert create_m1.status_code == 201
    e1 = create_m1.get_json()["earning"]
    assert e1["earned_by_role"] == "Mother"
    assert e1["status"] == "active"
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before + 1

    # Family Head adds earning on behalf of Member 2 -> succeeds & writes 1 log
    create_for_m2 = client.post(
        "/api/v1/earnings",
        json={
            "source": "Freelance",
            "note": "Logo design",
            "amount": 2500,
            "received_on": today_str,
            "type": "one_time",
            "earned_by_user_id": m2["user"]["id"],
        },
        headers=head_h,
    )
    assert create_for_m2.status_code == 201
    e2 = create_for_m2.get_json()["earning"]
    assert e2["earned_by_role"] == "Brother"
    assert e2["added_by_role"] == "Father"
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before + 2

    # Member 2 sees all family earnings (Option A visibility)
    list_m2 = client.get("/api/v1/earnings", headers=m2_h).get_json()
    assert list_m2["total"] == 2

    # Member 2 CANNOT edit or void Member 1's earning (403, no log added)
    logs_mid = ActivityLog.query.filter_by(family_id=fam["id"]).count()
    assert (
        client.patch(
            f"/api/v1/earnings/{e1['id']}",
            json={"amount": 99999},
            headers=m2_h,
        ).status_code
        == 403
    )
    assert (
        client.post(
            f"/api/v1/earnings/{e1['id']}/void",
            json={"reason": "Not mine"},
            headers=m2_h,
        ).status_code
        == 403
    )
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_mid

    # Creator (Member 1) can edit their own earning -> logs old & new values
    edit_res = client.patch(
        f"/api/v1/earnings/{e1['id']}",
        json={"amount": 25000, "note": "Updated school salary"},
        headers=m1_h,
    )
    assert edit_res.status_code == 200
    assert edit_res.get_json()["earning"]["amount"] == 25000
    edit_log = (
        ActivityLog.query.filter_by(family_id=fam["id"], action="earning_edited")
        .order_by(ActivityLog.id.desc())
        .first()
    )
    assert edit_log is not None
    assert edit_log.details["changes"]["amount"] == {"old": 24000, "new": 25000}

    # Family Head can also edit Member 1's earning
    head_edit = client.patch(
        f"/api/v1/earnings/{e1['id']}",
        json={"amount": 26000},
        headers=head_h,
    )
    assert head_edit.status_code == 200

    # Void requires a reason; failed void leaves no log
    logs_before_void = ActivityLog.query.filter_by(family_id=fam["id"]).count()
    assert (
        client.post(
            f"/api/v1/earnings/{e2['id']}/void",
            json={"reason": "   "},
            headers=head_h,
        ).status_code
        == 400
    )
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before_void

    # Hard DELETE is not permitted
    assert client.delete(f"/api/v1/earnings/{e2['id']}", headers=head_h).status_code == 405

    # Family Head voids e2 -> excluded from totals, visible in list & activity log
    void_res = client.post(
        f"/api/v1/earnings/{e2['id']}/void",
        json={"reason": "Duplicate entry"},
        headers=head_h,
    )
    assert void_res.status_code == 200
    assert void_res.get_json()["earning"]["status"] == "voided"
    assert void_res.get_json()["earning"]["void_reason"] == "Duplicate entry"

    # Cannot edit an already voided earning
    assert (
        client.patch(
            f"/api/v1/earnings/{e2['id']}",
            json={"amount": 3000},
            headers=head_h,
        ).status_code
        == 400
    )

    # Summary excludes voided earning (only 26000 active, not 28500)
    summary = client.get("/api/v1/earnings/summary", headers=m1_h).get_json()
    assert summary["earned"] == 26000
    assert summary["entry_count"] == 1

    # Activity filter ?action=earnings returns all earning activities including voided
    act_earnings = client.get(
        "/api/v1/activity?action=earnings", headers=m1_h
    ).get_json()
    actions = {item["action"] for item in act_earnings["items"]}
    assert actions == {"earning_added", "earning_edited", "earning_voided"}


def test_earnings_family_isolation_and_negative_summary_formulas(
    client, super_admin_headers
):
    _, head_a, m1_a, _, _ = _setup_family(
        client, super_admin_headers, "Family A", "fama"
    )
    _, head_b, _, _, _ = _setup_family(
        client, super_admin_headers, "Family B", "famb"
    )
    head_a_h = auth_headers(head_a["access_token"])
    m1_a_h = auth_headers(m1_a["access_token"])
    head_b_h = auth_headers(head_b["access_token"])

    today_str = date.today().isoformat()
    month_key = today_str[:7]

    # Family B adds an earning
    earn_b = client.post(
        "/api/v1/earnings",
        json={"source": "Business", "amount": 90000, "received_on": today_str},
        headers=head_b_h,
    ).get_json()["earning"]

    # Family A cannot list, edit, or void Family B's earning
    assert client.get("/api/v1/earnings", headers=head_a_h).get_json()["items"] == []
    assert (
        client.patch(
            f"/api/v1/earnings/{earn_b['id']}",
            json={"amount": 1},
            headers=head_a_h,
        ).status_code
        == 404
    )
    assert (
        client.post(
            f"/api/v1/earnings/{earn_b['id']}/void",
            json={"reason": "Hacked"},
            headers=head_a_h,
        ).status_code
        == 404
    )

    # Family A earns 10,000; uploads 15,000 in expenses; pays (clears) 12,000
    # -> left_now = -2,000, free_after_bills = -5,000
    client.post(
        "/api/v1/earnings",
        json={
            "source": "Salary",
            "note": "Part time",
            "amount": 10000,
            "received_on": today_str,
            "type": "monthly",
        },
        headers=head_a_h,
    )
    # Voided earning must NOT affect formulas
    voided = client.post(
        "/api/v1/earnings",
        json={"source": "Gift", "amount": 50000, "received_on": today_str},
        headers=head_a_h,
    ).get_json()["earning"]
    client.post(
        f"/api/v1/earnings/{voided['id']}/void",
        json={"reason": "Cancelled"},
        headers=head_a_h,
    )

    exp = client.post(
        "/api/v1/expenses",
        json={"title": "Medical", "description": "Hospital", "amount": 15000},
        headers=m1_a_h,
    ).get_json()["expense"]
    client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 12000},
        headers=head_a_h,
    )

    summary = client.get(
        f"/api/v1/earnings/summary?month={month_key}", headers=m1_a_h
    ).get_json()
    assert summary["earned"] == 10000
    assert summary["paid"] == 12000
    assert summary["uploaded"] == 15000
    assert summary["left_now"] == -2000
    assert summary["free_after_bills"] == -5000
    assert len(summary["series"]) == 6
    assert summary["series"][-1]["earned"] == 10000
    assert summary["series"][-1]["paid"] == 12000

    # Dashboard month card returns earned, paid, left_now matching the formulas
    dash = client.get("/api/v1/dashboard", headers=m1_a_h).get_json()
    cur = dash["months"][0]
    assert cur["earned"] == 10000
    assert cur["paid"] == 12000
    assert cur["left_now"] == -2000

    # Search, source, and member filters work
    filtered = client.get(
        f"/api/v1/earnings?month={month_key}&source=Salary&member_id={head_a['user']['id']}&q=part",
        headers=head_a_h,
    ).get_json()
    assert filtered["total"] == 1
    assert filtered["items"][0]["source"] == "Salary"
