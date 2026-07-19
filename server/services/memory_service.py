from typing import Dict, List
from uuid import uuid4

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from core.llm import get_llm_client
from db.chroma import get_vector_store
from models.entities import DEFAULT_USER_ID, MemoryORM, ProfileORM
from schemas.memory import MemoryRead


"""记忆服务：负责长期记忆的查询、写入、删除和相似召回。"""


class MemoryService:
    def __init__(self) -> None:
        self.llm = get_llm_client()
        self.vector_store = get_vector_store()

    async def list_memories(self, session: AsyncSession) -> List[MemoryRead]:
        """列出当前仍然启用的长期记忆。"""
        stmt = (
            select(MemoryORM)
            .where(MemoryORM.user_id == DEFAULT_USER_ID)
            .where(MemoryORM.active == 1)
            .order_by(MemoryORM.created_at.desc())
        )
        result = await session.execute(stmt)
        return [_to_memory_read(item) for item in result.scalars().all()]

    async def delete_memory(self, session: AsyncSession, memory_id: str) -> None:
        """软删除记忆，并同步删除向量索引。"""
        stmt = (
            select(MemoryORM)
            .where(MemoryORM.user_id == DEFAULT_USER_ID)
            .where(MemoryORM.id == memory_id)
        )
        result = await session.execute(stmt)
        item = result.scalar_one_or_none()
        if item is None:
            return
        item.active = 0
        await session.commit()
        self.vector_store.delete(memory_id)

    async def search_related_memories(
        self,
        session: AsyncSession,
        query: str,
        limit: int = 5,
    ) -> List[Dict]:
        """基于向量召回与当前输入最相关的长期记忆。"""
        vector = (await self.llm.embed([query]))[0]
        ids = self.vector_store.query(vector, limit=limit)
        if not ids:
            return []

        stmt = (
            select(MemoryORM)
            .where(MemoryORM.user_id == DEFAULT_USER_ID)
            .where(MemoryORM.id.in_(ids))
            .where(MemoryORM.active == 1)
        )
        result = await session.execute(stmt)
        items = {item.id: item for item in result.scalars().all()}
        ordered = []
        for memory_id in ids:
            item = items.get(memory_id)
            if item is None:
                continue
            ordered.append(
                {
                    "id": item.id,
                    "content": item.content,
                    "category": item.category,
                    "importance": item.importance,
                }
            )
        return ordered

    async def get_profile_summary(self, session: AsyncSession) -> str:
        """读取用户画像摘要；如果没有则创建默认画像。"""
        stmt = select(ProfileORM).where(ProfileORM.user_id == DEFAULT_USER_ID)
        result = await session.execute(stmt)
        item = result.scalar_one_or_none()
        if item is None:
            item = ProfileORM(
                id=DEFAULT_USER_ID,
                user_id=DEFAULT_USER_ID,
                summary="还在慢慢认识这个用户。",
            )
            session.add(item)
            await session.commit()
            return item.summary
        return item.summary or "还在慢慢认识这个用户。"

    async def scheduled_extract_memories(self) -> None:
        return None

    async def upsert_memory(
        self,
        session: AsyncSession,
        content: str,
        category: str = "事件",
        importance: int = 2,
    ) -> MemoryRead:
        """创建新的长期记忆，并写入向量库。"""
        item = MemoryORM(
            id="memory_{}".format(uuid4().hex),
            user_id=DEFAULT_USER_ID,
            content=content,
            category=category,
            importance=importance,
            active=1,
        )
        session.add(item)
        await session.commit()
        await session.refresh(item)

        vector = (await self.llm.embed([content]))[0]
        self.vector_store.upsert(item.id, content, vector, {"category": category})
        return _to_memory_read(item)


def _to_memory_read(item: MemoryORM) -> MemoryRead:
    return MemoryRead(
        id=item.id,
        content=item.content,
        category=item.category,
        importance=item.importance,
        active=bool(item.active),
        created_at=item.created_at.isoformat() if item.created_at else None,
    )
