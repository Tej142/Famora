import os

import click
from flask import Flask

from .dev_seed import seed_development_data
from .extensions import db
from .models import User, utc_now
from .security import hash_password, verify_password


def register_cli(app: Flask) -> None:
    @app.cli.command("seed-admin")
    def seed_admin_command():
        """Create the Super Admin account from SUPER_ADMIN_EMAIL and SUPER_ADMIN_PASSWORD."""
        email = os.getenv("SUPER_ADMIN_EMAIL", "").strip().lower()
        password = os.getenv("SUPER_ADMIN_PASSWORD", "")

        if not email or not password:
            raise click.ClickException(
                "SUPER_ADMIN_EMAIL and SUPER_ADMIN_PASSWORD environment variables are required."
            )
        if len(password) < 8:
            raise click.ClickException(
                "SUPER_ADMIN_PASSWORD must be at least 8 characters long."
            )

        existing = User.query.filter_by(email=email, access_level="super_admin").first()
        if existing is not None:
            click.echo(f"Super Admin already exists: {email}")
            return

        sibling_family = User.query.filter(
            User.email == email, User.access_level != "super_admin"
        ).first()
        if sibling_family is not None and verify_password(
            password, sibling_family.password_hash
        ):
            raise click.ClickException(
                "SUPER_ADMIN_PASSWORD must differ from the existing family password for this email."
            )

        admin = User(
            family_id=None,
            name="System Admin",
            email=email,
            password_hash=hash_password(password),
            role_label="Other",
            access_level="super_admin",
            can_clear=False,
            status="active",
            joined_at=utc_now(),
        )
        db.session.add(admin)
        db.session.commit()
        click.echo(f"Created Super Admin: {email}")

    @app.cli.command("seed-dev")
    def seed_dev_command():
        """Seed realistic sample families for local development ONLY."""
        if not app.debug and os.getenv("FLASK_ENV", "development") != "development":
            raise click.ClickException(
                "seed-dev can only be run in development mode."
            )

        result = seed_development_data()
        if result["status"] == "already_seeded":
            click.echo("Development sample data is already seeded.")
            return

        click.echo(
            "Seeded development families:\n"
            f"  - Sharma Family (code: {result['sharma_code']}, head: ramesh@sharma.dev / Password123!)\n"
            f"  - Patel Family  (code: {result['patel_code']}, head: amit@patel.dev / Password123!)"
        )
