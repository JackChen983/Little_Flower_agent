"""为聊天会话补充消息数量字段

Revision ID: 20260719_0002
Revises: 20260719_0001
Create Date: 2026-07-19 12:10:00
"""

from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260719_0002"
down_revision = "20260719_0001"
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if "chat_sessions" not in inspector.get_table_names():
        return

    columns = {item["name"] for item in inspector.get_columns("chat_sessions")}
    if "message_count" not in columns:
        op.add_column(
            "chat_sessions",
            sa.Column("message_count", sa.Integer(), nullable=False, server_default="0"),
        )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)
    if "chat_sessions" not in inspector.get_table_names():
        return

    columns = {item["name"] for item in inspector.get_columns("chat_sessions")}
    if "message_count" in columns:
        op.drop_column("chat_sessions", "message_count")
