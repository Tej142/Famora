"""Allow dual super_admin and family account per email

Revision ID: c8e2d1a94b7f
Revises: a4b3ad4c19c1
Create Date: 2026-12-12 15:58:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'c8e2d1a94b7f'
down_revision = 'a4b3ad4c19c1'
branch_labels = None
depends_on = None


def upgrade():
    with op.batch_alter_table('users', schema=None) as batch_op:
        batch_op.drop_index(batch_op.f('ix_users_email'))
        batch_op.create_index(batch_op.f('ix_users_email'), ['email'], unique=False)
        batch_op.create_index(
            'uq_users_non_admin_email',
            ['email'],
            unique=True,
            postgresql_where=sa.text("access_level != 'super_admin'"),
            sqlite_where=sa.text("access_level != 'super_admin'"),
        )
        batch_op.create_index(
            'uq_users_super_admin_email',
            ['email'],
            unique=True,
            postgresql_where=sa.text("access_level = 'super_admin'"),
            sqlite_where=sa.text("access_level = 'super_admin'"),
        )


def downgrade():
    with op.batch_alter_table('users', schema=None) as batch_op:
        batch_op.drop_index('uq_users_super_admin_email')
        batch_op.drop_index('uq_users_non_admin_email')
        batch_op.drop_index(batch_op.f('ix_users_email'))
        batch_op.create_index(batch_op.f('ix_users_email'), ['email'], unique=True)
