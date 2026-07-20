from datetime import datetime
import json
from typing import AsyncIterator, Dict, List, Optional
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from core.config import get_settings
from core.llm import get_llm_client
from core.prompts import INTENT_PROMPT, build_system_prompt
from models.entities import ChatSessionORM, DEFAULT_USER_ID, MessageORM
from schemas.chat import (
    ChatMessageRead,
    ChatMessageSyncRequest,
    ChatMessageUpsertRequest,
    ChatSessionCreateRequest,
    ChatSessionRead,
    ChatStreamRequest,
)
from services.memory_service import MemoryService


"""聊天服务：处理消息入库、意图判断、记忆召回和流式回复。"""


class ChatService:
    def __init__(self) -> None:
        self.settings = get_settings()
        self.llm = get_llm_client()
        self.memory_service = MemoryService()

    async def stream_chat(
        self,
        session: AsyncSession,
        payload: ChatStreamRequest,
    ) -> AsyncIterator[Dict]:
        """聊天主链路：保存用户消息，召回上下文，再流式输出回复。"""
        content = payload.content.strip()
        session_id = payload.session_id or "session-default"
        await self._ensure_chat_session(session, session_id, content)
        user_message = MessageORM(
            id="msg_{}".format(uuid4().hex),
            user_id=DEFAULT_USER_ID,
            session_id=session_id,
            role="user",
            content=content,
            msg_type="chat",
            status="done",
        )
        session.add(user_message)
        await session.commit()

        intent = self._normalize_mode_hint(payload.mode_hint)
        if intent is None:
            intent = await self._classify_intent(content)
        user_message.msg_type = intent
        await session.commit()

        recent_messages = await self._load_recent_messages(
            session,
            session_id,
            exclude_message_id=user_message.id,
        )
        related_memories = await self.memory_service.search_related_memories(
            session,
            content,
            limit=5,
        )
        profile_summary = await self.memory_service.get_profile_summary(session)

        system_prompt = build_system_prompt(
            ai_name=self.settings.ai_name,
            user_name=self.settings.user_name,
            profile_summary=profile_summary,
            memories=[item["content"] for item in related_memories],
            now=datetime.now(),
        )
        messages = [{"role": "system", "content": system_prompt}]
        messages.extend(recent_messages)
        if payload.history_hint:
            messages.append({"role": "system", "content": "历史摘要：{}".format(payload.history_hint)})
        messages.append({"role": "user", "content": content})

        reply_parts: List[str] = []
        async for delta in self.llm.chat_stream(messages):
            reply_parts.append(delta)
            yield {"delta": delta}

        assistant_message = MessageORM(
            id="msg_{}".format(uuid4().hex),
            user_id=DEFAULT_USER_ID,
            session_id=session_id,
            role="assistant",
            content="".join(reply_parts).strip() or "我在。",
            msg_type=intent,
            status="done",
        )
        session.add(assistant_message)
        await session.commit()
        await self._refresh_chat_session(session, session_id, content, assistant_message.content)

        yield {"done": True, "intent": intent}

    async def list_sessions(self, session: AsyncSession) -> List[ChatSessionRead]:
        stmt = (
            select(ChatSessionORM)
            .where(ChatSessionORM.user_id == DEFAULT_USER_ID)
            .order_by(ChatSessionORM.updated_at.desc())
        )
        result = await session.execute(stmt)
        return [_to_chat_session_read(item) for item in result.scalars().all()]

    async def create_session(
        self,
        session: AsyncSession,
        payload: ChatSessionCreateRequest,
    ) -> ChatSessionRead:
        session_id = (payload.session_id or "").strip() or "session_{}".format(uuid4().hex)
        existing = await session.get(ChatSessionORM, session_id)
        if existing is not None:
            return _to_chat_session_read(existing)

        title = (payload.title or "").strip() or "新的聊天"
        item = ChatSessionORM(
            id=session_id,
            user_id=DEFAULT_USER_ID,
            title=title,
            preview="",
            message_count=0,
        )
        session.add(item)
        await session.commit()
        await session.refresh(item)
        return _to_chat_session_read(item)

    async def list_messages(
        self,
        session: AsyncSession,
        session_id: str,
    ) -> List[ChatMessageRead]:
        await self._get_session_or_404(session, session_id)
        stmt = (
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
            .order_by(MessageORM.created_at.asc())
        )
        result = await session.execute(stmt)
        return [_to_chat_message_read(item) for item in result.scalars().all()]

    async def sync_messages(
        self,
        session: AsyncSession,
        session_id: str,
        payload: ChatMessageSyncRequest,
    ) -> List[ChatMessageRead]:
        chat_session = await self._get_session_or_404(session, session_id)
        existing_result = await session.execute(
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
        )
        for item in existing_result.scalars().all():
            await session.delete(item)
        await session.flush()

        ordered_messages = list(payload.messages)
        for index, message in enumerate(ordered_messages):
            session.add(_to_message_orm(session_id, message, index))

        chat_session.preview = _build_preview_from_payload(ordered_messages)
        chat_session.message_count = len(ordered_messages)
        if _is_default_title(chat_session.title):
            chat_session.title = _build_title_from_payload(
                ordered_messages,
                session_id,
            )
        chat_session.updated_at = datetime.now()
        await session.commit()
        return await self.list_messages(session, session_id)

    async def update_session(
        self,
        session: AsyncSession,
        session_id: str,
        title: Optional[str] = None,
        preview: Optional[str] = None,
        message_count: Optional[int] = None,
    ) -> ChatSessionRead:
        item = await self._get_session_or_404(session, session_id)
        if title is None and preview is None and message_count is None:
            raise HTTPException(status_code=400, detail="没有收到可更新的会话字段。")

        if title is not None:
            normalized = title.strip()
            if not normalized:
                raise HTTPException(status_code=422, detail="会话标题不能为空。")
            item.title = normalized
        if preview is not None:
            item.preview = preview.strip()
        if message_count is not None:
            item.message_count = max(0, int(message_count))
        item.updated_at = datetime.now()
        await session.commit()
        await session.refresh(item)
        return _to_chat_session_read(item)

    async def clear_session(
        self,
        session: AsyncSession,
        session_id: str,
    ) -> ChatSessionRead:
        item = await self._get_session_or_404(session, session_id)
        messages = await session.execute(
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
        )
        for message in messages.scalars().all():
            await session.delete(message)

        item.title = "新的聊天"
        item.preview = ""
        item.message_count = 0
        item.updated_at = datetime.now()
        await session.commit()
        await session.refresh(item)
        return _to_chat_session_read(item)

    async def delete_session(
        self,
        session: AsyncSession,
        session_id: str,
    ) -> None:
        item = await self._get_session_or_404(session, session_id)
        messages = await session.execute(
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
        )
        for message in messages.scalars().all():
            await session.delete(message)
        await session.delete(item)
        await session.commit()

    def _normalize_mode_hint(self, mode_hint: str) -> Optional[str]:
        if not mode_hint:
            return None
        normalized = mode_hint.strip().lower()
        if normalized in ("chat", "diary", "plan"):
            return normalized
        return None

    async def _classify_intent(self, content: str) -> str:
        """用轻量模型判断消息更偏聊天、日记还是计划。"""
        result = await self.llm.chat_json(
            [
                {"role": "system", "content": INTENT_PROMPT},
                {"role": "user", "content": content},
            ],
            use_lite=True,
        )
        intent = str(result.get("intent", "chat")).strip().lower()
        if intent not in ("chat", "diary", "plan"):
            return "chat"
        return intent

    async def _ensure_chat_session(
        self,
        session: AsyncSession,
        session_id: str,
        content: str,
    ) -> None:
        item = await session.get(ChatSessionORM, session_id)
        if item is not None:
            return

        session.add(
            ChatSessionORM(
                id=session_id,
                user_id=DEFAULT_USER_ID,
                title=_build_session_title(content, session_id),
                preview=content.strip(),
                message_count=0,
            )
        )
        await session.commit()

    async def _refresh_chat_session(
        self,
        session: AsyncSession,
        session_id: str,
        user_content: str,
        assistant_content: str,
    ) -> None:
        item = await session.get(ChatSessionORM, session_id)
        if item is None:
            return

        if not (item.title or "").strip():
            item.title = _build_session_title(user_content, session_id)
        item.preview = (assistant_content or user_content).strip()
        item.message_count = await self._count_messages(session, session_id)
        item.updated_at = datetime.now()
        await session.commit()

    async def _load_recent_messages(
        self,
        session: AsyncSession,
        session_id: str,
        exclude_message_id: Optional[str] = None,
    ) -> List[Dict[str, str]]:
        """读取最近若干条消息，作为聊天上下文。"""
        stmt = (
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
        )
        if exclude_message_id:
            stmt = stmt.where(MessageORM.id != exclude_message_id)
        stmt = stmt.order_by(MessageORM.created_at.desc()).limit(20)
        result = await session.execute(stmt)
        items = list(result.scalars().all())
        items.reverse()
        return [{"role": item.role, "content": item.content} for item in items]

    async def _count_messages(self, session: AsyncSession, session_id: str) -> int:
        stmt = (
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.session_id == session_id)
        )
        result = await session.execute(stmt)
        return len(result.scalars().all())

    async def _get_session_or_404(
        self,
        session: AsyncSession,
        session_id: str,
    ) -> ChatSessionORM:
        stmt = (
            select(ChatSessionORM)
            .where(ChatSessionORM.user_id == DEFAULT_USER_ID)
            .where(ChatSessionORM.id == session_id)
        )
        result = await session.execute(stmt)
        item = result.scalar_one_or_none()
        if item is None:
            raise HTTPException(status_code=404, detail="Chat session not found.")
        return item


def _build_session_title(content: str, session_id: str) -> str:
    normalized = content.strip()
    if not normalized:
        return "聊天 {}".format(session_id[-4:])
    return normalized if len(normalized) <= 20 else "{}...".format(normalized[:20])


def _build_title_from_payload(
    messages: List[ChatMessageUpsertRequest],
    session_id: str,
) -> str:
    for message in messages:
        if message.role != "user":
            continue
        content = message.content.strip()
        if not content:
            continue
        return _build_session_title(content, session_id)
    return "新的聊天"


def _build_preview_from_payload(messages: List[ChatMessageUpsertRequest]) -> str:
    for message in reversed(messages):
        content = message.content.strip()
        if content:
            return content
    return ""


def _is_default_title(title: str) -> bool:
    normalized = (title or "").strip()
    return normalized == "新的聊天" or normalized.startswith("新的聊天 ")


def _to_message_orm(
    session_id: str,
    item: ChatMessageUpsertRequest,
    index: int,
) -> MessageORM:
    created_at = _parse_created_at(item.created_at, index)
    return MessageORM(
        id=item.id,
        user_id=DEFAULT_USER_ID,
        session_id=session_id,
        role=_normalize_role(item.role),
        content=item.content,
        msg_type=_normalize_msg_type(item.msg_type),
        status=_normalize_status(item.status),
        plan_card_json=json.dumps(item.plan_card, ensure_ascii=False)
        if item.plan_card is not None
        else None,
        created_at=created_at,
    )


def _parse_created_at(value: Optional[str], index: int) -> datetime:
    if value:
        try:
            return datetime.fromisoformat(value)
        except ValueError:
            pass
    return datetime.now()


def _normalize_role(value: str) -> str:
    normalized = (value or "").strip().lower()
    return normalized if normalized in ("user", "assistant") else "assistant"


def _normalize_msg_type(value: str) -> str:
    normalized = (value or "").strip().lower()
    if normalized in ("chat", "diary", "plan", "feedback"):
        return normalized
    if normalized in ("plancard", "plan_card"):
        return "plan"
    return "chat"


def _normalize_status(value: str) -> str:
    normalized = (value or "").strip().lower()
    return normalized if normalized in ("sending", "streaming", "done", "failed") else "done"


def _parse_plan_card(raw: Optional[str]) -> Optional[dict]:
    if not raw:
        return None
    try:
        parsed = json.loads(raw)
    except json.JSONDecodeError:
        return None
    return parsed if isinstance(parsed, dict) else None


def _to_chat_session_read(item: ChatSessionORM) -> ChatSessionRead:
    return ChatSessionRead(
        id=item.id,
        title=item.title,
        preview=item.preview or "",
        message_count=item.message_count or 0,
        created_at=item.created_at.isoformat() if item.created_at else None,
        updated_at=item.updated_at.isoformat() if item.updated_at else None,
    )


def _to_chat_message_read(item: MessageORM) -> ChatMessageRead:
    return ChatMessageRead(
        id=item.id,
        session_id=item.session_id,
        role=item.role,
        content=item.content,
        msg_type=item.msg_type,
        status=item.status or "done",
        plan_card=_parse_plan_card(item.plan_card_json),
        created_at=item.created_at.isoformat() if item.created_at else None,
    )
