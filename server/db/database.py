from typing import AsyncGenerator, Optional, Tuple

from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from core.config import get_settings
from models.entities import (
    Base,
    ChatSessionORM,
    DEFAULT_USER_ID,
    MessageORM,
    ProfileORM,
    UserORM,
)


"""数据库入口：负责建表、初始化默认画像和提供异步会话。"""


settings = get_settings()
engine = create_async_engine(settings.database_url, future=True, echo=False)
SessionLocal = async_sessionmaker(engine, expire_on_commit=False, class_=AsyncSession)


async def init_db() -> None:
    """首次启动时建表，并补齐默认用户画像记录。"""
    async with engine.begin() as connection:
        await connection.run_sync(Base.metadata.create_all)
        await _ensure_compatibility_columns(connection)

    async with SessionLocal() as session:
        await _ensure_default_user(session)
        await _ensure_default_profile(session)
        await _backfill_chat_sessions(session)


async def get_db_session() -> AsyncGenerator[AsyncSession, None]:
    """为每个请求分发独立的异步数据库会话。"""
    async with SessionLocal() as session:
        yield session


async def _ensure_compatibility_columns(connection) -> None:
    """为旧版本数据库补齐新增字段，避免升级后启动失败。"""
    await connection.execute(
        text(
            "CREATE INDEX IF NOT EXISTS ix_messages_user_session_created "
            "ON messages (user_id, session_id, created_at)"
        )
    )
    await connection.execute(
        text(
            "CREATE INDEX IF NOT EXISTS ix_chat_sessions_user_updated "
            "ON chat_sessions (user_id, updated_at)"
        )
    )
    await connection.execute(
        text(
            "CREATE INDEX IF NOT EXISTS ix_plans_user_scheduled "
            "ON plans (user_id, scheduled_time)"
        )
    )
    await connection.execute(
        text(
            "CREATE INDEX IF NOT EXISTS ix_diaries_user_date "
            "ON diaries (user_id, date)"
        )
    )
    await _ensure_column(
        connection,
        table_name="chat_sessions",
        column_name="message_count",
        definition="INTEGER NOT NULL DEFAULT 0",
    )
    await _ensure_column(
        connection,
        table_name="messages",
        column_name="session_id",
        definition="VARCHAR NOT NULL DEFAULT 'session-default'",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_messages_session_id "
            "ON messages (session_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="messages",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_messages_user_id "
            "ON messages (user_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="messages",
        column_name="status",
        definition="VARCHAR NOT NULL DEFAULT 'done'",
    )
    await _ensure_column(
        connection,
        table_name="messages",
        column_name="plan_card_json",
        definition="TEXT",
    )
    await _ensure_column(
        connection,
        table_name="diaries",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_diaries_user_id "
            "ON diaries (user_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="plans",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_plans_user_id "
            "ON plans (user_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="mood_logs",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_mood_logs_user_id "
            "ON mood_logs (user_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="memories",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE INDEX IF NOT EXISTS ix_memories_user_id "
            "ON memories (user_id)"
        ),
    )
    await _ensure_column(
        connection,
        table_name="profile",
        column_name="user_id",
        definition="INTEGER NOT NULL DEFAULT 1",
        index_sql=(
            "CREATE UNIQUE INDEX IF NOT EXISTS ix_profile_user_id "
            "ON profile (user_id)"
        ),
    )


async def _ensure_column(
    connection,
    table_name: str,
    column_name: str,
    definition: str,
    index_sql: Optional[str] = None,
) -> None:
    result = await connection.execute(text(f"PRAGMA table_info({table_name})"))
    columns = {row[1] for row in result.fetchall()}
    if column_name not in columns:
        await connection.execute(
            text(
                f"ALTER TABLE {table_name} "
                f"ADD COLUMN {column_name} {definition}"
            )
        )
    if index_sql:
        await connection.execute(text(index_sql))


async def _ensure_default_user(session: AsyncSession) -> None:
    item = await session.get(UserORM, DEFAULT_USER_ID)
    if item is None:
        session.add(UserORM(id=DEFAULT_USER_ID, nickname="默认用户"))
        await session.commit()


async def _ensure_default_profile(session: AsyncSession) -> None:
    item = await session.get(ProfileORM, DEFAULT_USER_ID)
    if item is None:
        session.add(
            ProfileORM(
                id=DEFAULT_USER_ID,
                user_id=DEFAULT_USER_ID,
                summary="还在慢慢认识这个用户。",
            )
        )
        await session.commit()
        return

    if item.user_id != DEFAULT_USER_ID:
        item.user_id = DEFAULT_USER_ID
        await session.commit()


async def _backfill_chat_sessions(session: AsyncSession) -> None:
    stmt = text(
        """
        SELECT DISTINCT session_id
        FROM messages
        WHERE session_id IS NOT NULL AND TRIM(session_id) != ''
        """
    )
    result = await session.execute(stmt)
    existing_rows = await session.execute(text("SELECT id FROM chat_sessions"))
    existing_session_ids = {row[0] for row in existing_rows.fetchall()}

    changed = False
    for row in result.fetchall():
        session_id = row[0]
        if session_id in existing_session_ids:
            existing = await session.get(ChatSessionORM, session_id)
            if existing is not None:
                title, preview, message_count = await _session_snapshot(session, session_id)
                if not (existing.title or "").strip():
                    existing.title = title
                existing.preview = preview
                existing.message_count = message_count
                changed = True
            continue

        title, preview, message_count = await _session_snapshot(session, session_id)
        session.add(
            ChatSessionORM(
                id=session_id,
                user_id=DEFAULT_USER_ID,
                title=title,
                preview=preview,
                message_count=message_count,
            )
        )
        changed = True

    if changed:
        await session.commit()


async def _session_snapshot(session: AsyncSession, session_id: str) -> Tuple[str, str, int]:
    title_result = await session.execute(
        text(
            """
            SELECT content
            FROM messages
            WHERE session_id = :session_id AND role = 'user'
            ORDER BY created_at ASC
            LIMIT 1
            """
        ),
        {"session_id": session_id},
    )
    preview_result = await session.execute(
        text(
            """
            SELECT content
            FROM messages
            WHERE session_id = :session_id
            ORDER BY created_at DESC
            LIMIT 1
            """
        ),
        {"session_id": session_id},
    )
    count_result = await session.execute(
        text(
            """
            SELECT COUNT(1)
            FROM messages
            WHERE session_id = :session_id
            """
        ),
        {"session_id": session_id},
    )
    first_user_message = title_result.scalar_one_or_none() or ""
    latest_message = preview_result.scalar_one_or_none() or ""
    message_count = int(count_result.scalar_one() or 0)
    return (
        _build_session_title(first_user_message, session_id),
        latest_message.strip(),
        message_count,
    )


def _build_session_title(content: str, session_id: str) -> str:
    normalized = (content or "").strip()
    if not normalized:
        return "聊天 {}".format(session_id[-4:])
    return normalized if len(normalized) <= 20 else "{}...".format(normalized[:20])
