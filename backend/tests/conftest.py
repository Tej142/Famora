import pytest

from app import create_app
from app.extensions import db
from app.models import User, utc_now
from app.security import create_access_token, hash_password


@pytest.fixture()
def app():
    flask_app = create_app("testing")
    with flask_app.app_context():
        db.create_all()
        yield flask_app
        db.session.remove()
        db.drop_all()


@pytest.fixture()
def client(app):
    return app.test_client()


def auth_headers(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


@pytest.fixture()
def super_admin(app):
    user = User(
        family_id=None,
        name="System Admin",
        email="superadmin@example.com",
        password_hash=hash_password("SuperSecret123!"),
        role_label="Other",
        access_level="super_admin",
        can_clear=False,
        status="active",
        joined_at=utc_now(),
    )
    db.session.add(user)
    db.session.commit()
    return user


@pytest.fixture()
def super_admin_headers(super_admin):
    return auth_headers(create_access_token(super_admin))
