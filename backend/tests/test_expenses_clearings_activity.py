from app.models import ActivityLog, Clearing, Expense

from tests.conftest import auth_headers


def _create_family_with_members(client, super_admin_headers, fam_name: str, slug: str):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": fam_name},
        headers=super_admin_headers,
    ).get_json()["family"]

    head = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{slug} Head",
            "email": f"{slug}_head@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()

    member = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{slug} Member",
            "email": f"{slug}_member@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Brother",
        },
    ).get_json()

    pending = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{slug} Pending",
            "email": f"{slug}_pending@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Sister",
        },
    ).get_json()

    # Approve member, leave pending unapproved
    client.post(
        f"/api/v1/members/requests/{member['user']['id']}/approve",
        headers=auth_headers(head["access_token"]),
    )

    return fam, head, member, pending


def test_expense_upload_edit_clear_and_activity_rules(client, super_admin_headers):
    fam, head, member, _ = _create_family_with_members(
        client, super_admin_headers, "Sharma", "sharma"
    )
    head_headers = auth_headers(head["access_token"])
    member_headers = auth_headers(member["access_token"])

    # Grant can_clear ONLY to head
    client.patch(
        f"/api/v1/admin/users/{head['user']['id']}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )

    # Validation failure leaves NO expense and NO activity log entry
    logs_before = ActivityLog.query.filter_by(family_id=fam["id"]).count()
    bad_upload = client.post(
        "/api/v1/expenses",
        json={
            "title": "Books",
            "description": "x" * 101,
            "amount": 500,
        },
        headers=member_headers,
    )
    assert bad_upload.status_code == 400
    assert Expense.query.filter_by(family_id=fam["id"]).count() == 0
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before

    # Successful upload creates expense (computed status=pending) + 1 log entry
    up_res = client.post(
        "/api/v1/expenses",
        json={
            "title": "School books",
            "description": "Notebooks and textbooks",
            "amount": 1200,
            "category": "Education",
        },
        headers=member_headers,
    )
    assert up_res.status_code == 201
    exp = up_res.get_json()["expense"]
    assert exp["status"] == "pending"
    assert exp["cleared_amount"] == 0
    assert exp["remaining_amount"] == 1200
    assert exp["uploaded_by_role"] == "Brother"
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before + 1

    # Non-uploader (head) cannot edit member's expense
    other_edit = client.patch(
        f"/api/v1/expenses/{exp['id']}",
        json={"amount": 1300},
        headers=head_headers,
    )
    assert other_edit.status_code == 403
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before + 1

    # Uploader edits own expense while uncleared -> stores old & new in activity log
    own_edit = client.patch(
        f"/api/v1/expenses/{exp['id']}",
        json={"amount": 1500, "title": "School & art books"},
        headers=member_headers,
    )
    assert own_edit.status_code == 200
    assert own_edit.get_json()["expense"]["amount"] == 1500
    edit_log = (
        ActivityLog.query.filter_by(family_id=fam["id"], action="expense_edited")
        .order_by(ActivityLog.id.desc())
        .first()
    )
    assert edit_log is not None
    assert edit_log.details["changes"]["amount"] == {"old": 1200, "new": 1500}
    assert edit_log.details["changes"]["title"] == {
        "old": "School books",
        "new": "School & art books",
    }

    # Member without can_clear cannot clear -> rejected, no clearing/log added
    logs_before_clear = ActivityLog.query.filter_by(family_id=fam["id"]).count()
    forbid_clear = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 500},
        headers=member_headers,
    )
    assert forbid_clear.status_code == 403
    assert Clearing.query.count() == 0
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before_clear

    # Clearing more than remaining amount is rejected, no clearing/log added
    over_clear = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 1501},
        headers=head_headers,
    )
    assert over_clear.status_code == 400
    assert over_clear.get_json()["error"]["code"] == "invalid_clearing_amount"
    assert Clearing.query.count() == 0
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before_clear

    # Clearing 0 or negative is rejected
    zero_clear = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 0},
        headers=head_headers,
    )
    assert zero_clear.status_code == 400
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before_clear

    # Partial clearing succeeds -> computed status becomes partial, 1 log entry added
    part_clear = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 600},
        headers=head_headers,
    )
    assert part_clear.status_code == 201
    part_exp = part_clear.get_json()["expense"]
    assert part_exp["status"] == "partial"
    assert part_exp["cleared_amount"] == 600
    assert part_exp["remaining_amount"] == 900
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == logs_before_clear + 1

    # Uploader can NO LONGER edit once partially cleared
    post_clear_edit = client.patch(
        f"/api/v1/expenses/{exp['id']}",
        json={"amount": 2000},
        headers=member_headers,
    )
    assert post_clear_edit.status_code == 400
    assert post_clear_edit.get_json()["error"]["code"] == "cannot_edit_cleared_expense"

    # Attempting to clear > remaining (900) is rejected
    over_rem = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 901},
        headers=head_headers,
    )
    assert over_rem.status_code == 400

    # Full clearing of remaining 900 -> computed status becomes cleared
    full_clear = client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 900},
        headers=head_headers,
    )
    assert full_clear.status_code == 201
    full_exp = full_clear.get_json()["expense"]
    assert full_exp["status"] == "cleared"
    assert full_exp["cleared_amount"] == 1500
    assert full_exp["remaining_amount"] == 0

    # Cannot delete expenses in v1
    assert client.delete(f"/api/v1/expenses/{exp['id']}", headers=head_headers).status_code == 405


def test_family_isolation_across_all_phase2_endpoints(client, super_admin_headers):
    _, head_a, _, _ = _create_family_with_members(
        client, super_admin_headers, "Family A", "fama"
    )
    _, head_b, _, _ = _create_family_with_members(
        client, super_admin_headers, "Family B", "famb"
    )

    client.patch(
        f"/api/v1/admin/users/{head_a['user']['id']}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )

    head_a_headers = auth_headers(head_a["access_token"])
    head_b_headers = auth_headers(head_b["access_token"])

    # Family B uploads an expense
    exp_b = client.post(
        "/api/v1/expenses",
        json={"title": "Secret B Expense", "description": "Private", "amount": 5000},
        headers=head_b_headers,
    ).get_json()["expense"]

    # Family A cannot see it in list, detail, edit, clear, activity, or dashboard
    list_a = client.get("/api/v1/expenses", headers=head_a_headers).get_json()
    assert list_a["items"] == []

    assert (
        client.get(f"/api/v1/expenses/{exp_b['id']}", headers=head_a_headers).status_code
        == 404
    )
    assert (
        client.patch(
            f"/api/v1/expenses/{exp_b['id']}",
            json={"title": "Hacked"},
            headers=head_a_headers,
        ).status_code
        == 404
    )
    assert (
        client.post(
            "/api/v1/clearings",
            json={"expense_id": exp_b["id"], "amount": 100},
            headers=head_a_headers,
        ).status_code
        == 404
    )

    act_a = client.get("/api/v1/activity", headers=head_a_headers).get_json()
    assert all("Secret B Expense" not in item["summary"] for item in act_a["items"])

    dash_a = client.get("/api/v1/dashboard", headers=head_a_headers).get_json()
    assert dash_a["months"][0]["total_amount"] == 0


def test_pending_user_and_super_admin_cannot_access_family_data(
    client, super_admin_headers
):
    _, head, _, pending = _create_family_with_members(
        client, super_admin_headers, "Family C", "famc"
    )
    head_headers = auth_headers(head["access_token"])
    pending_headers = auth_headers(pending["access_token"])

    exp = client.post(
        "/api/v1/expenses",
        json={"title": "Internet", "description": "Fiber", "amount": 999},
        headers=head_headers,
    ).get_json()["expense"]

    for hdrs, expected_code in (
        (pending_headers, "approval_pending"),
        (super_admin_headers, "forbidden"),
    ):
        for method, path, body in (
            ("get", "/api/v1/expenses", None),
            ("post", "/api/v1/expenses", {"title": "X", "description": "Y", "amount": 10}),
            ("get", f"/api/v1/expenses/{exp['id']}", None),
            ("patch", f"/api/v1/expenses/{exp['id']}", {"title": "Z"}),
            ("post", "/api/v1/clearings", {"expense_id": exp["id"], "amount": 10}),
            ("get", "/api/v1/activity", None),
            ("get", "/api/v1/dashboard", None),
        ):
            res = getattr(client, method)(path, json=body, headers=hdrs)
            assert res.status_code == 403
            assert res.get_json()["error"]["code"] == expected_code


def test_activity_log_is_immutable_and_filterable(client, super_admin_headers):
    _, head, member, _ = _create_family_with_members(
        client, super_admin_headers, "Family D", "famd"
    )
    client.patch(
        f"/api/v1/admin/users/{head['user']['id']}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )
    head_headers = auth_headers(head["access_token"])
    member_headers = auth_headers(member["access_token"])

    exp = client.post(
        "/api/v1/expenses",
        json={"title": "Water cans", "description": "Monthly", "amount": 600},
        headers=member_headers,
    ).get_json()["expense"]
    client.post(
        "/api/v1/clearings",
        json={"expense_id": exp["id"], "amount": 600},
        headers=head_headers,
    )

    # Activity log cannot be updated or deleted
    for method in ("post", "put", "patch", "delete"):
        assert getattr(client, method)("/api/v1/activity", headers=head_headers).status_code == 405
    assert client.delete("/api/v1/activity/1", headers=head_headers).status_code == 404
    assert client.patch("/api/v1/activity/1", json={}, headers=head_headers).status_code == 404

    # Filter activity by action & search & member
    cleared_only = client.get(
        "/api/v1/activity?action=cleared&q=Water",
        headers=member_headers,
    ).get_json()
    assert cleared_only["total"] == 1
    assert cleared_only["items"][0]["action"] == "expense_cleared_full"

    member_only = client.get(
        f"/api/v1/activity?member_id={member['user']['id']}&action=uploaded",
        headers=head_headers,
    ).get_json()
    assert member_only["total"] == 1


def test_dashboard_totals_and_expense_filters(client, super_admin_headers):
    _, head, member, _ = _create_family_with_members(
        client, super_admin_headers, "Family E", "fame"
    )
    client.patch(
        f"/api/v1/admin/users/{head['user']['id']}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )
    head_headers = auth_headers(head["access_token"])
    member_headers = auth_headers(member["access_token"])

    # Create 3 expenses: 1 cleared (1000), 1 partial (2000 with 800 cleared -> 1200 remaining), 1 pending (500)
    e1 = client.post(
        "/api/v1/expenses",
        json={"title": "Gas", "description": "LPG", "amount": 1000},
        headers=head_headers,
    ).get_json()["expense"]
    e2 = client.post(
        "/api/v1/expenses",
        json={"title": "Groceries", "description": "Veggies", "amount": 2000},
        headers=member_headers,
    ).get_json()["expense"]
    client.post(
        "/api/v1/expenses",
        json={"title": "Internet", "description": "Broadband", "amount": 500},
        headers=member_headers,
    )

    client.post(
        "/api/v1/clearings",
        json={"expense_id": e1["id"], "amount": 1000},
        headers=head_headers,
    )
    client.post(
        "/api/v1/clearings",
        json={"expense_id": e2["id"], "amount": 800},
        headers=head_headers,
    )

    dash = client.get("/api/v1/dashboard", headers=member_headers).get_json()
    current = dash["months"][0]
    assert current["is_current"] is True
    assert current["total_amount"] == 3500
    assert current["cleared_amount"] == 1800
    assert current["remaining_amount"] == 1200
    assert current["pending_amount"] == 500
    assert (
        current["cleared_amount"]
        + current["remaining_amount"]
        + current["pending_amount"]
        == current["total_amount"]
    )
    assert len(dash["recent_activity"]) == 5

    # Expense status & member filters
    partial_list = client.get(
        f"/api/v1/expenses?status=partial&member_id={member['user']['id']}",
        headers=head_headers,
    ).get_json()
    assert partial_list["total"] == 1
    assert partial_list["items"][0]["title"] == "Groceries"
    assert partial_list["summary"]["total_amount"] == 2000


def test_seed_dev_populates_realistic_isolated_families(app, client, monkeypatch):
    monkeypatch.setenv("FLASK_ENV", "development")
    runner = app.test_cli_runner()
    res = runner.invoke(args=["seed-dev"])
    assert res.exit_code == 0
    assert "Sharma Family" in res.output

    # Idempotent second run
    res2 = runner.invoke(args=["seed-dev"])
    assert res2.exit_code == 0

    login = client.post(
        "/api/v1/auth/login",
        json={"email": "ramesh@sharma.dev", "password": "Password123!"},
    )
    assert login.status_code == 200
    token = login.get_json()["access_token"]
    dash = client.get("/api/v1/dashboard", headers=auth_headers(token))
    assert dash.status_code == 200
    assert len(dash.get_json()["months"]) >= 3

