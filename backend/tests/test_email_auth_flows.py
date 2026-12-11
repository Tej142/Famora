import json
from io import BytesIO

from app.email_service import send_signup_otp_email
from app.models import ActivityLog


def test_signup_otp_flow_and_attempt_limits(app, client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Kapoor Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    # Step 1: Request signup OTP for first member (Family Head)
    req_res = client.post(
        "/api/v1/auth/signup/request-otp",
        json={
            "name": "Arjun",
            "email": "arjun@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    )
    assert req_res.status_code == 200
    outbox = app.extensions["sent_emails"]
    assert len(outbox) == 1
    assert outbox[0]["to_email"] == "arjun@example.com"
    otp_1 = outbox[0]["meta"]["otp"]
    assert len(otp_1) == 6 and otp_1.isdigit()

    # Wrong OTP fails and locks after 5 attempts
    wrong_otp = "000000" if otp_1 != "000000" else "999999"
    for _ in range(5):
        r = client.post(
            "/api/v1/auth/signup/verify-otp",
            json={"email": "arjun@example.com", "otp": wrong_otp},
        )
        assert r.status_code == 400
    locked = client.post(
        "/api/v1/auth/signup/verify-otp",
        json={"email": "arjun@example.com", "otp": otp_1},
    )
    assert locked.status_code == 429

    # Resend fresh OTP and verify
    client.post(
        "/api/v1/auth/signup/request-otp",
        json={
            "name": "Arjun",
            "email": "arjun@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    )
    otp_2 = outbox[-1]["meta"]["otp"]
    ver_res = client.post(
        "/api/v1/auth/signup/verify-otp",
        json={"email": "arjun@example.com", "otp": otp_2},
    )
    assert ver_res.status_code == 201
    head_data = ver_res.get_json()
    assert head_data["user"]["access_level"] == "family_head"
    assert head_data["user"]["status"] == "active"

    # Second member via OTP becomes pending and logs join_requested
    client.post(
        "/api/v1/auth/signup/request-otp",
        json={
            "name": "Meera",
            "email": "meera@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Mother",
        },
    )
    otp_meera = outbox[-1]["meta"]["otp"]
    ver_meera = client.post(
        "/api/v1/auth/signup/verify-otp",
        json={"email": "meera@example.com", "otp": otp_meera},
    )
    assert ver_meera.status_code == 201
    assert ver_meera.get_json()["user"]["status"] == "pending"
    assert ActivityLog.query.filter_by(family_id=fam["id"], action="join_requested").count() == 1


def test_signin_code_flow_and_no_enumeration(app, client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Rao Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Kiran",
            "email": "kiran@example.com",
            "password": "Password123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    )

    # Unknown email returns 200 without sending an email
    unknown = client.post(
        "/api/v1/auth/signin-code/request",
        json={"email": "nobody@example.com"},
    )
    assert unknown.status_code == 200
    assert len(app.extensions.get("sent_emails", [])) == 0

    # Valid email sends 6-digit code
    req = client.post(
        "/api/v1/auth/signin-code/request",
        json={"email": "kiran@example.com"},
    )
    assert req.status_code == 200
    outbox = app.extensions["sent_emails"]
    assert len(outbox) == 1
    code = outbox[0]["meta"]["code"]

    # Verify code returns tokens
    ver = client.post(
        "/api/v1/auth/signin-code/verify",
        json={"email": "kiran@example.com", "code": code},
    )
    assert ver.status_code == 200
    assert "access_token" in ver.get_json()
    assert "refresh_token" in ver.get_json()

    # Reusing same code fails
    reuse = client.post(
        "/api/v1/auth/signin-code/verify",
        json={"email": "kiran@example.com", "code": code},
    )
    assert reuse.status_code == 400


def test_password_reset_link_revokes_refresh_tokens(app, client, super_admin_headers):
    fam = client.post(
        "/api/v1/admin/families",
        json={"name": "Bose Family"},
        headers=super_admin_headers,
    ).get_json()["family"]

    signup = client.post(
        "/api/v1/auth/signup",
        json={
            "name": "Anand",
            "email": "anand@example.com",
            "password": "OldPassword123!",
            "family_code": fam["code"],
            "role": "Father",
        },
    ).get_json()
    old_refresh = signup["refresh_token"]

    # Request reset link
    res = client.post(
        "/api/v1/auth/password-reset/request",
        json={"email": "anand@example.com"},
    )
    assert res.status_code == 200
    outbox = app.extensions["sent_emails"]
    assert len(outbox) == 1
    token = outbox[0]["meta"]["token"]
    reset_url = outbox[0]["meta"]["reset_url"]
    assert f"/reset-password?token={token}" in reset_url

    # Confirm password reset
    confirm = client.post(
        "/api/v1/auth/password-reset/confirm",
        json={"token": token, "new_password": "NewPassword456!"},
    )
    assert confirm.status_code == 200

    # Prior refresh token is revoked
    ref = client.post("/api/v1/auth/refresh", json={"refresh_token": old_refresh})
    assert ref.status_code == 401

    # Old password fails, new password succeeds
    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "anand@example.com", "password": "OldPassword123!"},
        ).status_code
        == 401
    )
    assert (
        client.post(
            "/api/v1/auth/login",
            json={"email": "anand@example.com", "password": "NewPassword456!"},
        ).status_code
        == 200
    )

    # Reusing reset token fails
    reuse = client.post(
        "/api/v1/auth/password-reset/confirm",
        json={"token": token, "new_password": "AnotherPassword789!"},
    )
    assert reuse.status_code == 400


def test_brevo_http_request_payload_with_api_key(app, monkeypatch):
    captured = {}

    class _DummyResponse:
        status = 201

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def read(self):
            return b'{"messageId":"123"}'

    def fake_urlopen(req, timeout=10):
        captured["url"] = req.full_url
        captured["headers"] = {k.lower(): v for k, v in req.header_items()}
        captured["body"] = json.loads(req.data.decode("utf-8"))
        return _DummyResponse()

    monkeypatch.setattr("urllib.request.urlopen", fake_urlopen)
    app.config["TESTING"] = False
    app.config["BREVO_API_KEY"] = "xkeysib-live-test-placeholder"
    app.config["BREVO_SENDER_EMAIL"] = "sender@familyledger.app"

    try:
        send_signup_otp_email(
            to_email="user@example.com",
            name="Ramesh",
            otp="654321",
        )
    finally:
        app.config["TESTING"] = True

    assert captured["url"] == "https://api.brevo.com/v3/smtp/email"
    assert captured["headers"]["api-key"] == "xkeysib-live-test-placeholder"
    assert captured["body"]["to"][0]["email"] == "user@example.com"
    assert "654321" in captured["body"]["textContent"]
