import os
from datetime import timedelta
from pathlib import Path

BASE_DIR = Path(__file__).resolve().parent.parent


def _normalize_db_url(url: str | None, default_sqlite_name: str) -> str:
    if not url:
        return f"sqlite:///{(BASE_DIR / default_sqlite_name).as_posix()}"
    if url.startswith("postgres://"):
        return url.replace("postgres://", "postgresql+psycopg2://", 1)
    if url.startswith("postgresql+psycopg://"):
        return url.replace("postgresql+psycopg://", "postgresql+psycopg2://", 1)
    if url.startswith("postgresql://"):
        return url.replace("postgresql://", "postgresql+psycopg2://", 1)
    return url


def _parse_cors_origins(raw: str | None) -> list[str] | str:
    if not raw or raw.strip() == "*":
        return "*"
    origins = [o.strip() for o in raw.split(",") if o.strip()]
    return origins or "*"


class BaseConfig:
    SECRET_KEY = os.getenv("SECRET_KEY", "dev-insecure-secret-change-me")
    JWT_SECRET_KEY = os.getenv("JWT_SECRET_KEY", SECRET_KEY)
    JWT_ACCESS_EXPIRES = timedelta(
        minutes=int(os.getenv("JWT_ACCESS_EXPIRES_MINUTES", "15"))
    )
    JWT_REFRESH_EXPIRES = timedelta(
        days=int(os.getenv("JWT_REFRESH_EXPIRES_DAYS", "30"))
    )

    SQLALCHEMY_TRACK_MODIFICATIONS = False
    SQLALCHEMY_DATABASE_URI = _normalize_db_url(
        os.getenv("DATABASE_URL"), "family_ledger_dev.db"
    )
    SQLALCHEMY_ENGINE_OPTIONS = (
        {"pool_pre_ping": True, "pool_recycle": 300}
        if not SQLALCHEMY_DATABASE_URI.startswith("sqlite")
        else {}
    )

    CORS_ORIGINS = _parse_cors_origins(os.getenv("CORS_ORIGINS", "*"))
    AUTH_ACCESS_COOKIE_NAME = os.getenv(
        "AUTH_ACCESS_COOKIE_NAME", "famora_access_token"
    ).strip()
    AUTH_REFRESH_COOKIE_NAME = os.getenv(
        "AUTH_REFRESH_COOKIE_NAME", "famora_refresh_token"
    ).strip()
    AUTH_COOKIE_SAMESITE = os.getenv("AUTH_COOKIE_SAMESITE", "Lax").strip()
    AUTH_COOKIE_SECURE = os.getenv("AUTH_COOKIE_SECURE", "false").lower() == "true"
    RATELIMIT_ENABLED = True
    RATELIMIT_STORAGE_URI = os.getenv("RATELIMIT_STORAGE_URI", "memory://")
    RATELIMIT_HEADERS_ENABLED = True

    BREVO_API_KEY = os.getenv("BREVO_API_KEY", "").strip()
    BREVO_SENDER_EMAIL = os.getenv(
        "BREVO_SENDER_EMAIL", "noreply@familyledger.app"
    ).strip()
    BREVO_SENDER_NAME = os.getenv("BREVO_SENDER_NAME", "Famora").strip()
    APP_PUBLIC_URL = os.getenv("APP_PUBLIC_URL", "http://localhost:8080").strip()
    EMAIL_OTP_EXPIRES = timedelta(
        minutes=int(os.getenv("EMAIL_OTP_EXPIRES_MINUTES", "10"))
    )
    SIGNIN_CODE_EXPIRES = timedelta(
        minutes=int(os.getenv("SIGNIN_CODE_EXPIRES_MINUTES", "10"))
    )
    PASSWORD_RESET_EXPIRES = timedelta(
        minutes=int(os.getenv("PASSWORD_RESET_EXPIRES_MINUTES", "30"))
    )

    JSON_SORT_KEYS = False
    TESTING = False


class DevelopmentConfig(BaseConfig):
    DEBUG = True


class TestingConfig(BaseConfig):
    TESTING = True
    SQLALCHEMY_DATABASE_URI = "sqlite:///:memory:"
    RATELIMIT_ENABLED = False
    SECRET_KEY = "test-secret-key-at-least-32-bytes-long!!"
    JWT_SECRET_KEY = "test-jwt-secret-key-at-least-32-bytes!!"


class ProductionConfig(BaseConfig):
    DEBUG = False
    TRUST_PROXY = os.getenv("TRUST_PROXY", "true").lower() == "true"
    AUTH_COOKIE_SECURE = os.getenv("AUTH_COOKIE_SECURE", "true").lower() == "true"


CONFIG_MAP = {
    "development": DevelopmentConfig,
    "testing": TestingConfig,
    "production": ProductionConfig,
}
