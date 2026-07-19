"""初始化智能陪伴数据库结构

Revision ID: 20260719_0001
Revises:
Create Date: 2026-07-19 11:30:00
"""

from __future__ import annotations

from alembic import op
import sqlalchemy as sa


revision = "20260719_0001"
down_revision = None
branch_labels = None
depends_on = None


def upgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if "users" not in inspector.get_table_names():
        op.create_table(
            "users",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("nickname", sa.String(), nullable=False, server_default="默认用户"),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        inspector = sa.inspect(bind)

    if "chat_sessions" not in inspector.get_table_names():
        op.create_table(
            "chat_sessions",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("title", sa.String(), nullable=False, server_default="新的聊天"),
            sa.Column("preview", sa.Text(), nullable=True),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
            sa.Column("updated_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_chat_sessions_user_id", "chat_sessions", ["user_id"])
        inspector = sa.inspect(bind)

    if "messages" not in inspector.get_table_names():
        op.create_table(
            "messages",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column(
                "session_id",
                sa.String(),
                nullable=False,
                server_default="session-default",
            ),
            sa.Column("role", sa.String(), nullable=False),
            sa.Column("content", sa.Text(), nullable=False),
            sa.Column("msg_type", sa.String(), nullable=False, server_default="chat"),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_messages_user_id", "messages", ["user_id"])
        op.create_index("ix_messages_session_id", "messages", ["session_id"])
        inspector = sa.inspect(bind)

    if "diaries" not in inspector.get_table_names():
        op.create_table(
            "diaries",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("date", sa.String(), nullable=False),
            sa.Column("raw_content", sa.Text(), nullable=False),
            sa.Column("polished_content", sa.Text(), nullable=False),
            sa.Column("mood_tag", sa.String(), nullable=True),
            sa.Column("mood_score", sa.Integer(), nullable=True),
            sa.Column("style", sa.String(), nullable=False, server_default="default"),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_diaries_user_id", "diaries", ["user_id"])
        op.create_index("ix_diaries_date", "diaries", ["date"], unique=True)
        inspector = sa.inspect(bind)

    if "plans" not in inspector.get_table_names():
        op.create_table(
            "plans",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("title", sa.String(), nullable=False),
            sa.Column("detail", sa.Text(), nullable=True),
            sa.Column("scheduled_time", sa.String(), nullable=False),
            sa.Column("priority", sa.Integer(), nullable=False, server_default="2"),
            sa.Column("status", sa.String(), nullable=False, server_default="pending"),
            sa.Column("source_msg_id", sa.String(), nullable=True),
            sa.Column("notify_enabled", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_plans_user_id", "plans", ["user_id"])
        op.create_index("ix_plans_scheduled_time", "plans", ["scheduled_time"])
        inspector = sa.inspect(bind)

    if "mood_logs" not in inspector.get_table_names():
        op.create_table(
            "mood_logs",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("date", sa.String(), nullable=False),
            sa.Column("score", sa.Integer(), nullable=False),
            sa.Column("tag", sa.String(), nullable=True),
            sa.Column("note", sa.Text(), nullable=True),
        )
        op.create_index("ix_mood_logs_user_id", "mood_logs", ["user_id"])
        op.create_index("ix_mood_logs_date", "mood_logs", ["date"], unique=True)
        inspector = sa.inspect(bind)

    if "memories" not in inspector.get_table_names():
        op.create_table(
            "memories",
            sa.Column("id", sa.String(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("content", sa.Text(), nullable=False),
            sa.Column("category", sa.String(), nullable=True),
            sa.Column("importance", sa.Integer(), nullable=False, server_default="2"),
            sa.Column("active", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("created_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_memories_user_id", "memories", ["user_id"])
        inspector = sa.inspect(bind)

    if "profile" not in inspector.get_table_names():
        op.create_table(
            "profile",
            sa.Column("id", sa.Integer(), primary_key=True),
            sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
            sa.Column("summary", sa.Text(), nullable=True),
            sa.Column("updated_at", sa.DateTime(), nullable=False, server_default=sa.func.now()),
        )
        op.create_index("ix_profile_user_id", "profile", ["user_id"], unique=True)
        inspector = sa.inspect(bind)

    _ensure_column(
        inspector,
        "messages",
        "session_id",
        sa.Column("session_id", sa.String(), nullable=False, server_default="session-default"),
        "ix_messages_session_id",
    )
    _ensure_column(
        inspector,
        "messages",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_messages_user_id",
    )
    _ensure_column(
        inspector,
        "diaries",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_diaries_user_id",
    )
    _ensure_column(
        inspector,
        "plans",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_plans_user_id",
    )
    _ensure_column(
        inspector,
        "mood_logs",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_mood_logs_user_id",
    )
    _ensure_column(
        inspector,
        "memories",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_memories_user_id",
    )
    _ensure_column(
        inspector,
        "profile",
        "user_id",
        sa.Column("user_id", sa.Integer(), nullable=False, server_default="1"),
        "ix_profile_user_id",
        unique=True,
    )


def downgrade() -> None:
    bind = op.get_bind()
    inspector = sa.inspect(bind)

    if "chat_sessions" in inspector.get_table_names():
        if _has_index(inspector, "chat_sessions", "ix_chat_sessions_user_id"):
            op.drop_index("ix_chat_sessions_user_id", table_name="chat_sessions")
        op.drop_table("chat_sessions")

    for table_name, index_names in [
        ("messages", ["ix_messages_user_id", "ix_messages_session_id"]),
        ("diaries", ["ix_diaries_user_id", "ix_diaries_date"]),
        ("plans", ["ix_plans_user_id", "ix_plans_scheduled_time"]),
        ("mood_logs", ["ix_mood_logs_user_id", "ix_mood_logs_date"]),
        ("memories", ["ix_memories_user_id"]),
        ("profile", ["ix_profile_user_id"]),
    ]:
        if table_name in inspector.get_table_names():
            for index_name in index_names:
                if _has_index(inspector, table_name, index_name):
                    op.drop_index(index_name, table_name=table_name)
            op.drop_table(table_name)

    if "users" in inspector.get_table_names():
        op.drop_table("users")


def _ensure_column(
    inspector: sa.Inspector,
    table_name: str,
    column_name: str,
    column: sa.Column,
    index_name: str,
    unique: bool = False,
) -> None:
    if table_name not in inspector.get_table_names():
        return

    columns = {item["name"] for item in inspector.get_columns(table_name)}
    if column_name not in columns:
        op.add_column(table_name, column)
        inspector = sa.inspect(op.get_bind())

    if not _has_index(inspector, table_name, index_name):
        op.create_index(index_name, table_name, [column_name], unique=unique)


def _has_index(inspector: sa.Inspector, table_name: str, index_name: str) -> bool:
    indexes = inspector.get_indexes(table_name)
    for item in indexes:
        if item["name"] == index_name:
            return True
    return False
