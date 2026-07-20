"""为聊天消息补充状态与计划卡字段

Revision ID: 20260719_0003
Revises: 20260719_0002
Create Date: 2026-07-19 12:45:00
"""

from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260719_0003"
down_revision = "20260719_0002"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if "messages" not in inspector.get_table_names():
        return

    columns = {item["name"] for item in inspector.get_columns("messages")}
    if "status" not in columns:
        op.add_column(
            "messages",
            sa.Column("status", sa.String(), nullable=False, server_default="done"),
        )
    if "plan_card_json" not in columns:
        op.add_column(
            "messages",
            sa.Column("plan_card_json", sa.Text(), nullable=True),
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if "messages" not in inspector.get_table_names():
        return

    columns = {item["name"] for item in inspector.get_columns("messages")}
    if "plan_card_json" in columns:
        op.drop_column("messages", "plan_card_json")
    if "status" in columns:
        op.drop_column("messages", "status")
