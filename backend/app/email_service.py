import html
import json
import urllib.error
import urllib.request

from flask import current_app

from .errors import ApiError

BREVO_API_URL = "https://api.brevo.com/v3/smtp/email"
PLACEHOLDER_KEY = "your-brevo-api-key-here"


def send_transactional_email(
    *,
    to_email: str,
    to_name: str,
    subject: str,
    html_content: str,
    text_content: str,
    meta: dict | None = None,
) -> None:
    """Send a transactional email via Brevo v3 SMTP API (recorded in testing)."""
    if current_app.config.get("TESTING"):
        outbox = current_app.extensions.setdefault("sent_emails", [])
        outbox.append(
            {
                "to_email": to_email,
                "to_name": to_name,
                "subject": subject,
                "html_content": html_content,
                "text_content": text_content,
                "meta": meta or {},
            }
        )
        return

    api_key = (current_app.config.get("BREVO_API_KEY") or "").strip()
    sender_email = current_app.config.get(
        "BREVO_SENDER_EMAIL", "noreply@familyledger.app"
    )
    sender_name = current_app.config.get("BREVO_SENDER_NAME", "Family Ledger")

    if not api_key or api_key == PLACEHOLDER_KEY:
        if not current_app.debug:
            raise ApiError(
                "email_not_configured",
                "Email delivery is not configured on the server.",
                503,
            )
        current_app.logger.warning(
            "BREVO_API_KEY placeholder in use — logging email instead of sending.\n"
            "To: %s <%s>\nSubject: %s\n%s",
            to_name,
            to_email,
            subject,
            text_content,
        )
        return

    payload = {
        "sender": {"name": sender_name, "email": sender_email},
        "to": [{"email": to_email, "name": to_name or to_email}],
        "subject": subject,
        "htmlContent": html_content,
        "textContent": text_content,
    }
    req = urllib.request.Request(
        BREVO_API_URL,
        data=json.dumps(payload).encode("utf-8"),
        headers={
            "accept": "application/json",
            "api-key": api_key,
            "content-type": "application/json",
        },
        method="POST",
    )

    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            if resp.status >= 400:
                raise ApiError(
                    "email_delivery_failed",
                    "Could not send verification email. Please try again.",
                    502,
                )
    except urllib.error.HTTPError as exc:
        body = exc.read().decode("utf-8", errors="ignore")
        current_app.logger.error("Brevo HTTP error %s: %s", exc.code, body)
        raise ApiError(
            "email_delivery_failed",
            "Could not send verification email. Please try again.",
            502,
        ) from exc
    except urllib.error.URLError as exc:
        current_app.logger.error("Brevo network error: %s", exc.reason)
        raise ApiError(
            "email_delivery_failed",
            "Could not reach email service. Please try again.",
            502,
        ) from exc


def _wrap_html(title: str, body_html: str) -> str:
    return (
        '<div style="font-family:Inter,Arial,sans-serif;background:#F6F7F5;'
        'padding:32px 16px;color:#1C2B22;">'
        '<div style="max-width:480px;margin:0 auto;background:#FFFFFF;'
        'border:1px solid #E3E8E3;border-radius:16px;padding:28px;">'
        '<div style="font-weight:700;font-size:16px;color:#1F4D33;'
        'margin-bottom:16px;">Family Ledger</div>'
        f'<h2 style="margin:0 0 12px 0;font-size:20px;color:#1C2B22;">{html.escape(title)}</h2>'
        f"{body_html}"
        '<p style="margin:24px 0 0 0;font-size:12px;color:#5F6F66;">'
        "If you did not request this email, you can safely ignore it.</p>"
        "</div></div>"
    )


def send_signup_otp_email(*, to_email: str, name: str, otp: str) -> None:
    safe_name = html.escape(name or "there")
    safe_otp = html.escape(otp)
    html_body = _wrap_html(
        "Verify your email address",
        f"<p>Hi {safe_name},</p>"
        "<p>Use this 6-digit verification code to complete your Family Ledger account creation:</p>"
        f'<div style="font-size:28px;font-weight:700;letter-spacing:6px;'
        f'background:#F4FAF5;border:1px solid #2F7D4F;border-radius:12px;'
        f'padding:14px 20px;text-align:center;color:#1F4D33;margin:16px 0;">{safe_otp}</div>'
        "<p style='font-size:13px;color:#5F6F66;'>This code expires in 10 minutes.</p>",
    )
    text_body = (
        f"Hi {name or 'there'},\n\n"
        f"Your Family Ledger account verification code is: {otp}\n"
        "This code expires in 10 minutes.\n"
    )
    send_transactional_email(
        to_email=to_email,
        to_name=name,
        subject="Your Family Ledger verification code",
        html_content=html_body,
        text_content=text_body,
        meta={"purpose": "signup_otp", "otp": otp},
    )


def send_signin_code_email(*, to_email: str, name: str, code: str) -> None:
    safe_name = html.escape(name or "there")
    safe_code = html.escape(code)
    html_body = _wrap_html(
        "Your Family Ledger sign-in code",
        f"<p>Hi {safe_name},</p>"
        "<p>Enter this 6-digit sign-in code to access your Family Ledger account:</p>"
        f'<div style="font-size:28px;font-weight:700;letter-spacing:6px;'
        f'background:#F4FAF5;border:1px solid #2F7D4F;border-radius:12px;'
        f'padding:14px 20px;text-align:center;color:#1F4D33;margin:16px 0;">{safe_code}</div>'
        "<p style='font-size:13px;color:#5F6F66;'>This code expires in 10 minutes.</p>",
    )
    text_body = (
        f"Hi {name or 'there'},\n\n"
        f"Your Family Ledger sign-in code is: {code}\n"
        "This code expires in 10 minutes.\n"
    )
    send_transactional_email(
        to_email=to_email,
        to_name=name,
        subject="Your Family Ledger sign-in code",
        html_content=html_body,
        text_content=text_body,
        meta={"purpose": "signin_code", "code": code},
    )


def send_password_reset_email(
    *, to_email: str, name: str, reset_url: str, raw_token: str
) -> None:
    safe_name = html.escape(name or "there")
    safe_url = html.escape(reset_url, quote=True)
    safe_token = html.escape(raw_token)
    html_body = _wrap_html(
        "Reset your password",
        f"<p>Hi {safe_name},</p>"
        "<p>Click the button below to choose a new password for your Family Ledger account:</p>"
        f'<p style="margin:20px 0;"><a href="{safe_url}" '
        'style="display:inline-block;background:#1F4D33;color:#FFFFFF;'
        'text-decoration:none;font-weight:600;padding:12px 22px;border-radius:10px;">'
        "Reset password</a></p>"
        f'<p style="font-size:12px;color:#5F6F66;">Or copy this link:<br>{safe_url}</p>'
        f'<p style="font-size:12px;color:#5F6F66;">Reset token: <code>{safe_token}</code></p>'
        "<p style='font-size:13px;color:#5F6F66;'>This link expires in 30 minutes.</p>",
    )
    text_body = (
        f"Hi {name or 'there'},\n\n"
        f"Reset your Family Ledger password using this link:\n{reset_url}\n\n"
        f"Reset token: {raw_token}\n"
        "This link expires in 30 minutes.\n"
    )
    send_transactional_email(
        to_email=to_email,
        to_name=name,
        subject="Reset your Family Ledger password",
        html_content=html_body,
        text_content=text_body,
        meta={
            "purpose": "password_reset",
            "reset_url": reset_url,
            "token": raw_token,
        },
    )
