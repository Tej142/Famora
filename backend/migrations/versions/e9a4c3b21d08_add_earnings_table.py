"""Add earnings table and activity_log earning_id

Revision ID: e9a4c3b21d08
Revises: c8e2d1a94b7f
Create Date: 2026-12-12 19:35:00.000000

"""
from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision = 'e9a4c3b21d08'
down_revision = 'c8e2d1a94b7f'
branch_labels = None
depends_on = None


def upgrade():
    op.create_table(
        'earnings',
        sa.Column('id', sa.Integer(), nullable=False),
        sa.Column('family_id', sa.Integer(), nullable=False),
        sa.Column('earned_by_user_id', sa.Integer(), nullable=False),
        sa.Column('added_by_user_id', sa.Integer(), nullable=False),
        sa.Column('source', sa.String(length=32), nullable=False),
        sa.Column('note', sa.String(length=100), nullable=False),
        sa.Column('amount', sa.Integer(), nullable=False),
        sa.Column('received_on', sa.Date(), nullable=False),
        sa.Column('type', sa.String(length=20), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False),
        sa.Column('void_reason', sa.String(length=200), nullable=True),
        sa.Column('created_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('updated_at', sa.DateTime(timezone=True), nullable=False),
        sa.CheckConstraint('amount > 0', name='ck_earnings_amount_positive'),
        sa.ForeignKeyConstraint(['added_by_user_id'], ['users.id']),
        sa.ForeignKeyConstraint(['earned_by_user_id'], ['users.id']),
        sa.ForeignKeyConstraint(['family_id'], ['families.id']),
        sa.PrimaryKeyConstraint('id'),
    )
    with op.batch_alter_table('earnings', schema=None) as batch_op:
        batch_op.create_index(batch_op.f('ix_earnings_added_by_user_id'), ['added_by_user_id'], unique=False)
        batch_op.create_index(batch_op.f('ix_earnings_created_at'), ['created_at'], unique=False)
        batch_op.create_index(batch_op.f('ix_earnings_earned_by_user_id'), ['earned_by_user_id'], unique=False)
        batch_op.create_index(batch_op.f('ix_earnings_family_id'), ['family_id'], unique=False)
        batch_op.create_index(batch_op.f('ix_earnings_received_on'), ['received_on'], unique=False)
        batch_op.create_index(batch_op.f('ix_earnings_status'), ['status'], unique=False)

    with op.batch_alter_table('activity_log', schema=None) as batch_op:
        batch_op.add_column(sa.Column('earning_id', sa.Integer(), nullable=True))
        batch_op.create_index(batch_op.f('ix_activity_log_earning_id'), ['earning_id'], unique=False)
        batch_op.create_foreign_key(
            'fk_activity_log_earning_id', 'earnings', ['earning_id'], ['id']
        )


def downgrade():
    with op.batch_alter_table('activity_log', schema=None) as batch_op:
        batch_op.drop_constraint('fk_activity_log_earning_id', type_='foreignkey')
        batch_op.drop_index(batch_op.f('ix_activity_log_earning_id'))
        batch_op.drop_column('earning_id')

    with op.batch_alter_table('earnings', schema=None) as batch_op:
        batch_op.drop_index(batch_op.f('ix_earnings_status'))
        batch_op.drop_index(batch_op.f('ix_earnings_received_on'))
        batch_op.drop_index(batch_op.f('ix_earnings_family_id'))
        batch_op.drop_index(batch_op.f('ix_earnings_earned_by_user_id'))
        batch_op.drop_index(batch_op.f('ix_earnings_created_at'))
        batch_op.drop_index(batch_op.f('ix_earnings_added_by_user_id'))

    op.drop_table('earnings')
