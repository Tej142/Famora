from flask import Blueprint

from .activity import activity_bp
from .admin import admin_bp
from .auth import auth_bp
from .clearings import clearings_bp
from .dashboard import dashboard_bp
from .earnings import earnings_bp
from .expenses import expenses_bp
from .health import health_bp
from .members import members_bp

api_v1_bp = Blueprint("api_v1", __name__, url_prefix="/api/v1")
api_v1_bp.register_blueprint(health_bp)
api_v1_bp.register_blueprint(auth_bp)
api_v1_bp.register_blueprint(admin_bp)
api_v1_bp.register_blueprint(members_bp)
api_v1_bp.register_blueprint(expenses_bp)
api_v1_bp.register_blueprint(clearings_bp)
api_v1_bp.register_blueprint(earnings_bp)
api_v1_bp.register_blueprint(activity_bp)
api_v1_bp.register_blueprint(dashboard_bp)
