import os

from dotenv import load_dotenv
from flask import Flask, request
from werkzeug.middleware.proxy_fix import ProxyFix

from . import models  # noqa: F401 - ensures SQLAlchemy registers all models for migrations
from .api.v1 import api_v1_bp
from .cli import register_cli
from .config import CONFIG_MAP
from .errors import register_error_handlers
from .extensions import cors, db, limiter, migrate

_INSECURE_DEFAULTS = {
    "dev-insecure-secret-change-me",
    "replace-with-a-random-32-byte-secret",
    "replace-with-another-random-32-byte-secret",
}


def create_app(config_name: str | None = None) -> Flask:
    """Create and configure the Family Ledger Flask application."""
    load_dotenv()

    env_name = config_name or os.getenv("FLASK_ENV", "development")
    config_cls = CONFIG_MAP.get(env_name, CONFIG_MAP["development"])

    app = Flask(__name__)
    app.config.from_object(config_cls)

    if env_name == "production":
        if (
            app.config.get("SECRET_KEY") in _INSECURE_DEFAULTS
            or app.config.get("JWT_SECRET_KEY") in _INSECURE_DEFAULTS
        ):
            raise RuntimeError(
                "SECRET_KEY and JWT_SECRET_KEY must be set to strong random values in production."
            )
        if app.config.get("TRUST_PROXY", True):
            app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)

    db.init_app(app)
    migrate.init_app(app, db)
    cors.init_app(
        app,
        resources={r"/api/*": {"origins": app.config["CORS_ORIGINS"]}},
        supports_credentials=False,
    )
    limiter.init_app(app)

    @app.after_request
    def add_security_headers(response):
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "no-referrer")
        if request.path.startswith("/api/"):
            response.headers.setdefault("Cache-Control", "no-store")
        return response

    register_error_handlers(app)
    register_cli(app)
    app.register_blueprint(api_v1_bp)

    return app
