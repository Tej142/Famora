from flask import Blueprint, jsonify
from sqlalchemy import text

from ...extensions import db

health_bp = Blueprint("health", __name__)


@health_bp.get("/health")
def health_check():
    """Verify API process and database connectivity."""
    try:
        db.session.execute(text("SELECT 1"))
        return jsonify({"status": "ok", "database": "ok"}), 200
    except Exception:
        return (
            jsonify(
                {
                    "error": {
                        "code": "database_unavailable",
                        "message": "Database check failed.",
                    }
                }
            ),
            503,
        )
