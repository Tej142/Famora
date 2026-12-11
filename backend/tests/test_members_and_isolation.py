from app.models import ActivityLog

from tests.conftest import auth_headers


def _setup_family(client, super_admin_headers, name: str, head_email: str):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": name},
        headers=super_admin_headers,
    ).get_json()["family"]
    head = client.post(
        "/api/v1/auth/signup",
        json={
            "name": f"{name} Head",
            "email": head_email,
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()
    return fam, head


def test_join_request_approval_rejection_and_removal_flow(client, super_admin_headers):
    fam, head = _setup_family(client, super_admin_headers, "Family A", "heada@example.com")
    head_headers = auth_headers(head["access_token"])

    # Two users request to join
    r1 = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Lakshmi",
            "email": "lakshmi@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Mother",
        },
    ).get_json()
    r2 = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Ravi",
            "email": "ravi@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Uncle",
        },
    ).get_json()

    lakshmi_headers = auth_headers(r1["access_token"])

    # Pending user can check /auth/me, but cannot read family members
    assert client.get("/api/v1/auth/me", headers=lakshmi_headers).status_code == 200
    pending_members = client.get("/api/v1/members", headers=lakshmi_headers)
    assert pending_members.status_code == 403
    assert pending_members.get_json()["error"]["code"] == "approval_pending"

    # Family Head sees 2 pending join requests
    reqs = client.get("/api/v1/members/requests", headers=head_headers)
    assert reqs.status_code == 200
    assert reqs.get_json()["total"] == 2

    # Approve Lakshmi
    app_res = client.post(
        f"/api/v1/members/requests/{r1['user']['id']}/approve",
        headers=head_headers,
    )
    assert app_res.status_code == 200
    assert app_res.get_json()["member"]["status"] == "active"

    # Now Lakshmi can read active members, but does NOT see family code or join requests
    mem_view = client.get("/api/v1/members", headers=lakshmi_headers)
    assert mem_view.status_code == 200
    assert mem_view.get_json()["family"]["code"] is None
    assert client.get("/api/v1/members/requests", headers=lakshmi_headers).status_code == 403

    # Reject Ravi -> Ravi loses access completely
    rej_res = client.post(
        f"/api/v1/members/requests/{r2['user']['id']}/reject",
        headers=head_headers,
    )
    assert rej_res.status_code == 200
    assert rej_res.get_json()["member"]["status"] == "rejected"
    assert client.get("/api/v1/auth/me", headers=auth_headers(r2["access_token"])).status_code == 403

    # Remove Lakshmi -> Lakshmi loses access immediately
    rem_res = client.post(
        f"/api/v1/members/{r1['user']['id']}/remove",
        headers=head_headers,
    )
    assert rem_res.status_code == 200
    assert rem_res.get_json()["member"]["status"] == "removed"
    assert client.get("/api/v1/members", headers=lakshmi_headers).status_code == 403

    # Failed second removal writes no extra log entry
    log_count_before = ActivityLog.query.filter_by(family_id=fam["id"]).count()
    fail_rem = client.post(
        f"/api/v1/members/{r1['user']['id']}/remove",
        headers=head_headers,
    )
    assert fail_rem.status_code == 400
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == log_count_before


def test_family_isolation_on_members_and_requests(client, super_admin_headers):
    fam_a, head_a = _setup_family(client, super_admin_headers, "Family A", "heada@example.com")
    fam_b, head_b = _setup_family(client, super_admin_headers, "Family B", "headb@example.com")

    pending_b = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "B Pending",
            "email": "bpending@example.com",
            "password": "Password123!",
            "family_code": fam_b["code"],
            "role": "Brother",
        },
    ).get_json()

    head_a_headers = auth_headers(head_a["access_token"])

    # Family A Head cannot see Family B members or pending requests
    list_a = client.get("/api/v1/members", headers=head_a_headers).get_json()
    assert [m["id"] for m in list_a["items"]] == [head_a["user"]["id"]]

    reqs_a = client.get("/api/v1/members/requests", headers=head_a_headers).get_json()
    assert reqs_a["total"] == 0

    # Family A Head cannot approve/reject Family B's pending request or remove Family B's Head
    assert (
        client.post(
            f"/api/v1/members/requests/{pending_b['user']['id']}/approve",
            headers=head_a_headers,
        ).status_code
        == 404
    )
    assert (
        client.post(
            f"/api/v1/members/requests/{pending_b['user']['id']}/reject",
            headers=head_a_headers,
        ).status_code
        == 404
    )
    assert (
        client.post(
            f"/api/v1/members/{head_b['user']['id']}/remove",
            headers=head_a_headers,
        ).status_code
        == 404
    )
