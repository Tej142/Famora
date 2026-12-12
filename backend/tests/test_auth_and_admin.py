import re

from app.extensions import db
from app.models import ActivityLog, CODE_ALPHABET, Family, User

from tests.conftest import auth_headers


def test_seed_admin_cli_requires_env_and_creates_idempotently(app, monkeypatch):
    runner = app.test_cli_runner()

    monkeypatch.delenv("SUPER_ADMIN_EMAIL", raising=False)
    monkeypatch.delenv("SUPER_ADMIN_PASSWORD", raising=False)
    fail_res = runner.invoke(args=["seed-admin"])
    assert fail_res.exit_code != 0

    monkeypatch.setenv("SUPER_ADMIN_EMAIL", "admin@family.test")
    monkeypatch.setenv("SUPER_ADMIN_PASSWORD", "StrongPass123!")
    ok_res = runner.invoke(args=["seed-admin"])
    assert ok_res.exit_code == 0
    assert "Created Super Admin" in ok_res.output

    admin = User.query.filter_by(email="admin@family.test").first()
    assert admin is not None
    assert admin.access_level == "super_admin"
    assert admin.status == "active"

    # Second run is idempotent
    second_res = runner.invoke(args=["seed-admin"])
    assert second_res.exit_code == 0
    assert "already exists" in second_res.output


def test_family_code_lifecycle_and_signup_approval_rules(client, super_admin_headers):
    # Create family code as Super Admin
    res = client.post(
        "/api/v1/admin/families",
        json={"name": "Sharma Family"},
        headers=super_admin_headers,
    )
    assert res.status_code == 201
    family = res.get_json()["family"]
    code = family["code"]
    assert re.fullmatch(rf"[{CODE_ALPHABET}]{{4}}-[{CODE_ALPHABET}]{{4}}-[{CODE_ALPHABET}]{{4}}", code)

    # First user becomes Family Head and is active immediately
    head_res = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Ramesh",
            "email": "ramesh@example.com",
            "password": "Password123!",
            "family_code": code,
            "role": "Father",
        },
    )
    assert head_res.status_code == 201
    head_data = head_res.get_json()
    assert head_data["user"]["access_level"] == "family_head"
    assert head_data["user"]["status"] == "active"
    assert head_data["user"]["can_clear"] is False
    head_token = head_data["access_token"]

    # Non-admin cannot create or deactivate family codes
    forbid_create = client.post(
        "/api/v1/admin/families",
        json={"name": "Other"},
        headers=auth_headers(head_token),
    )
    assert forbid_create.status_code == 403

    # Second user signs up -> pending + join_requested activity log entry
    mem_res = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Lakshmi",
            "email": "lakshmi@example.com",
            "password": "Password123!",
            "family_code": code,
            "role": "Mother",
        },
    )
    assert mem_res.status_code == 201
    mem_data = mem_res.get_json()
    assert mem_data["user"]["access_level"] == "member"
    assert mem_data["user"]["status"] == "pending"
    assert mem_data["user"]["can_clear"] is False

    logs = ActivityLog.query.filter_by(family_id=family["id"]).all()
    assert len(logs) == 1
    assert logs[0].action == "join_requested"
    assert logs[0].target_user_id == mem_data["user"]["id"]

    # Deactivate family code -> blocks new signups, keeps existing family & members
    deact_res = client.post(
        f"/api/v1/admin/families/{family['id']}/deactivate",
        headers=super_admin_headers,
    )
    assert deact_res.status_code == 200
    assert deact_res.get_json()["family"]["is_active"] is False

    blocked_signup = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Karthik",
            "email": "karthik@example.com",
            "password": "Password123!",
            "family_code": code,
            "role": "Brother",
        },
    )
    assert blocked_signup.status_code == 403
    assert blocked_signup.get_json()["error"]["code"] == "family_code_inactive"

    # Existing active Family Head can still access their family
    members_res = client.get("/api/v1/members", headers=auth_headers(head_token))
    assert members_res.status_code == 200
    assert members_res.get_json()["total"] == 1


def test_refresh_rotation_reuse_detection_and_account_deletion(client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Verma Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    signup = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Amit",
            "email": "amit@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()

    refresh_1 = signup["refresh_token"]
    access_1 = signup["access_token"]

    # Rotate refresh token
    rot_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_1})
    assert rot_res.status_code == 200
    refresh_2 = rot_res.get_json()["refresh_token"]
    assert refresh_2 != refresh_1

    # Replaying refresh_1 triggers reuse detection and revokes refresh_2 too
    replay_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_1})
    assert replay_res.status_code == 401
    assert replay_res.get_json()["error"]["code"] == "refresh_token_reused"

    revoked_res = client.post("/api/v1/auth/refresh", json={"refresh_token": refresh_2})
    assert revoked_res.status_code == 401

    # Login again and delete own account
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": "amit@example.com", "password": "Password123!"},
    )
    assert login_res.status_code == 200
    new_access = login_res.get_json()["access_token"]

    del_res = client.delete(
        "/api/v1/auth/me",
        json={"password": "Password123!"},
        headers=auth_headers(new_access),
    )
    assert del_res.status_code == 200

    # Access token is immediately blocked
    me_res = client.get("/api/v1/auth/me", headers=auth_headers(access_1))
    assert me_res.status_code == 403


def test_super_admin_can_clear_suspend_and_family_isolation(client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Nair Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    head = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Suresh",
            "email": "suresh@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()
    head_id = head["user"]["id"]
    head_token = head["access_token"]

    # Super Admin cannot read family members endpoint
    assert client.get("/api/v1/members", headers=super_admin_headers).status_code == 403

    # Only Super Admin can toggle can_clear
    non_admin_toggle = client.patch(
        f"/api/v1/admin/users/{head_id}/can-clear",
        json={"can_clear": True},
        headers=auth_headers(head_token),
    )
    assert non_admin_toggle.status_code == 403

    # Invalid payload leaves no log entry
    bad_toggle = client.patch(
        f"/api/v1/admin/users/{head_id}/can-clear",
        json={"can_clear": "yes"},
        headers=super_admin_headers,
    )
    assert bad_toggle.status_code == 400
    assert ActivityLog.query.filter_by(family_id=fam["id"]).count() == 0

    # Valid toggle updates user and writes exactly one activity_log entry
    ok_toggle = client.patch(
        f"/api/v1/admin/users/{head_id}/can-clear",
        json={"can_clear": True},
        headers=super_admin_headers,
    )
    assert ok_toggle.status_code == 200
    assert ok_toggle.get_json()["user"]["can_clear"] is True
    logs = ActivityLog.query.filter_by(family_id=fam["id"]).all()
    assert len(logs) == 1
    assert logs[0].action == "can_clear_changed"

    # Suspend blocks user immediately
    susp_res = client.patch(
        f"/api/v1/admin/users/{head_id}/suspend",
        json={"suspended": True},
        headers=super_admin_headers,
    )
    assert susp_res.status_code == 200
    assert susp_res.get_json()["user"]["status"] == "suspended"

    assert client.get("/api/v1/auth/me", headers=auth_headers(head_token)).status_code == 403
    relogin = client.post(
        "/api/v1/auth/login",
        json={"email": "suresh@example.com", "password": "Password123!"},
    )
    assert relogin.status_code == 403


def test_update_profile_and_change_password(client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Mehta Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    signup = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Vikram",
            "email": "vikram@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()
    headers = auth_headers(signup["access_token"])

    # Invalid role rejected
    bad_role = client.patch(
        "/api/v1/auth/me",
        json={"role": "Boss"},
        headers=headers,
    )
    assert bad_role.status_code == 400

    # Wrong current password rejected
    bad_pw = client.patch(
        "/api/v1/auth/me",
        json={"current_password": "WrongPassword!", "new_password": "NewPassword123!"},
        headers=headers,
    )
    assert bad_pw.status_code == 401

    # Valid profile + password update succeeds
    ok_res = client.patch(
        "/api/v1/auth/me",
        json={
            "name": "Vikram Mehta",
            "role": "Uncle",
            "current_password": "Password123!",
            "new_password": "NewPassword123!",
        },
        headers=headers,
    )
    assert ok_res.status_code == 200
    updated_user = ok_res.get_json()["user"]
    assert updated_user["name"] == "Vikram Mehta"
    assert updated_user["role_label"] == "Uncle"

    # Can log in with new password
    login_res = client.post(
        "/api/v1/auth/login",
        json={"email": "vikram@example.com", "password": "NewPassword123!"},
    )
    assert login_res.status_code == 200


def test_super_admin_with_family_routes_by_password(client, super_admin, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Admin Own Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    # Super Admin cannot use the exact same password for their family account
    same_pw = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Admin Family",
            "email": super_admin.email,
            "password": "SuperSecret123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    )
    assert same_pw.status_code == 400

    # Super Admin can sign up for a family with a distinct family password
    fam_signup = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Admin Family",
            "email": super_admin.email,
            "password": "FamilyPass123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    )
    assert fam_signup.status_code == 201
    assert fam_signup.get_json()["user"]["access_level"] == "family_head"
    assert fam_signup.get_json()["user"]["family_id"] == fam["id"]

    # Duplicate family signup for the same email is still blocked
    dup_fam = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Duplicate",
            "email": super_admin.email,
            "password": "AnotherPass123!",
            "family_code": fam["code"],
            "role": "Brother",
        },
    )
    assert dup_fam.status_code == 409

    # Signing in with Super Admin password opens Super Admin persona
    admin_login = client.post(
        "/api/v1/auth/login",
        json={"email": super_admin.email, "password": "SuperSecret123!"},
    )
    assert admin_login.status_code == 200
    admin_body = admin_login.get_json()
    assert admin_body["user"]["access_level"] == "super_admin"
    assert admin_body["user"]["family_id"] is None
    assert (
        client.get(
            "/api/v1/admin/families",
            headers=auth_headers(admin_body["access_token"]),
        ).status_code
        == 200
    )
    assert (
        client.get(
            "/api/v1/expenses",
            headers=auth_headers(admin_body["access_token"]),
        ).status_code
        == 403
    )

    # Signing in with Family password opens Family persona
    fam_login = client.post(
        "/api/v1/auth/login",
        json={"email": super_admin.email, "password": "FamilyPass123!"},
    )
    assert fam_login.status_code == 200
    fam_body = fam_login.get_json()
    assert fam_body["user"]["access_level"] == "family_head"
    assert fam_body["user"]["family_id"] == fam["id"]
    assert (
        client.get(
            "/api/v1/expenses",
            headers=auth_headers(fam_body["access_token"]),
        ).status_code
        == 200
    )
    assert (
        client.get(
            "/api/v1/admin/families",
            headers=auth_headers(fam_body["access_token"]),
        ).status_code
        == 403
    )

    # Changing family password to match Super Admin password is rejected
    collide = client.patch(
        "/api/v1/auth/me",
        json={
            "current_password": "FamilyPass123!",
            "new_password": "SuperSecret123!",
        },
        headers=auth_headers(fam_body["access_token"]),
    )
    assert collide.status_code == 400


def test_cookie_auth_refresh_logout_and_origin_guard(client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Cookie Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    # Sign up sets HttpOnly cookies on the test client cookie jar
    signup_res = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Meera",
            "email": "meera@cookie.test",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Mother",
        },
    )
    assert signup_res.status_code == 201
    set_cookies = signup_res.headers.getlist("Set-Cookie")
    assert any("famora_access_token=" in c and "HttpOnly" in c for c in set_cookies)
    assert any("famora_refresh_token=" in c and "HttpOnly" in c for c in set_cookies)

    # Cookie-authenticated GET works without Authorization header
    me_res = client.get("/api/v1/auth/me")
    assert me_res.status_code == 200
    assert me_res.get_json()["user"]["email"] == "meera@cookie.test"

    # Cross-origin mutation with cookie is blocked by Origin check
    csrf_res = client.post(
        "/api/v1/expenses",
        json={"title": "Evil", "amount": 100},
        headers={"Origin": "https://evil.example"},
    )
    assert csrf_res.status_code == 403

    # Same-origin mutation with cookie succeeds
    ok_exp = client.post(
        "/api/v1/expenses",
        json={"title": "Groceries", "amount": 500},
        headers={"Origin": "http://localhost"},
    )
    assert ok_exp.status_code == 201

    # Cookie-only refresh rotates tokens and sets new cookies
    refresh_res = client.post("/api/v1/auth/refresh", json={})
    assert refresh_res.status_code == 200
    assert refresh_res.get_json()["user"]["email"] == "meera@cookie.test"

    # Cookie-only logout revokes refresh token and clears cookies
    logout_res = client.post("/api/v1/auth/logout", json={})
    assert logout_res.status_code == 200
    assert client.get("/api/v1/auth/me").status_code == 401
    assert client.post("/api/v1/auth/refresh", json={}).status_code == 400
