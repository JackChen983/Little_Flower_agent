from datetime import date, datetime
from typing import List
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from core.llm import get_llm_client
from core.prompts import DIARY_POLISH_PROMPT
from models.entities import DEFAULT_USER_ID, DiaryORM, MessageORM, MoodLogORM
from schemas.diary import DiaryRead


"""日记服务：负责碎片汇总、润色生成、风格重写和情绪落库。"""


class DiaryService:
    def __init__(self) -> None:
        self.llm = get_llm_client()

    async def add_material(
        self,
        session: AsyncSession,
        date_text: str,
        material: str,
    ) -> DiaryRead:
        """给某天追加素材；如果当天没有日记，则先创建一篇草稿。"""
        diary_date = _parse_date(date_text)
        trimmed = material.strip()
        if not trimmed:
            raise HTTPException(status_code=422, detail="素材内容不能为空。")

        existing = await self._get_diary(session, diary_date)
        if existing is None:
            existing = DiaryORM(
                id="diary_{}".format(uuid4().hex),
                user_id=DEFAULT_USER_ID,
                date=diary_date.isoformat(),
                raw_content=trimmed,
                polished_content="",
                mood_tag="待整理",
                mood_score=3,
                style="draft",
            )
            session.add(existing)
        else:
            existing.raw_content = (
                trimmed
                if not existing.raw_content.strip()
                else "{}；{}".format(existing.raw_content, trimmed)
            )
            existing.polished_content = ""
            existing.mood_tag = "待整理"
            existing.mood_score = 3
            existing.style = "draft"

        await session.commit()
        await session.refresh(existing)
        return _to_diary_read(existing)

    async def generate_diary(self, session: AsyncSession, date_text: str) -> DiaryRead:
        """按日期汇总日记素材，并生成润色后的日记内容。"""
        diary_date = _parse_date(date_text)
        existing = await self._get_diary(session, diary_date)
        raw_content = await self._build_raw_content(session, diary_date)
        payload = await self.llm.chat_json(
            [
                {"role": "system", "content": DIARY_POLISH_PROMPT},
                {"role": "user", "content": raw_content},
            ],
            use_lite=False,
        )

        polished = payload.get("polished_content", raw_content)
        mood_tag = payload.get("mood_tag", "平稳")
        mood_score = int(payload.get("mood_score", 3))

        if existing is None:
            existing = DiaryORM(
                id="diary_{}".format(uuid4().hex),
                user_id=DEFAULT_USER_ID,
                date=diary_date.isoformat(),
                raw_content=raw_content,
                polished_content=polished,
                mood_tag=mood_tag,
                mood_score=mood_score,
                style="default",
            )
            session.add(existing)
        else:
            existing.raw_content = raw_content
            existing.polished_content = polished
            existing.mood_tag = mood_tag
            existing.mood_score = mood_score

        await self._upsert_mood_log(session, diary_date, mood_tag, mood_score)
        await session.commit()
        await session.refresh(existing)
        return _to_diary_read(existing)

    async def regenerate_diary(
        self,
        session: AsyncSession,
        date_text: str,
        style: str,
    ) -> DiaryRead:
        """按指定风格重写日记正文，但不改原始素材。"""
        item = await self.generate_diary(session, date_text)
        db_item = await self._get_diary(session, _parse_date(date_text))
        db_item.style = style
        if style in {"simple", "concise"}:
            db_item.polished_content = "今天先记下这些：{}。".format(db_item.raw_content)
        elif style == "delicate":
            db_item.polished_content = (
                "今天的感受像慢慢摊开的纸页：{}。等回头看时，会更明白自己在意的是什么。"
            ).format(db_item.raw_content)
        elif style == "personal":
            db_item.polished_content = (
                "如果按更像自己说话的方式写，大概会是这样：{}。"
            ).format(db_item.raw_content)
        else:
            db_item.polished_content = item.polished_content
        await session.commit()
        await session.refresh(db_item)
        return _to_diary_read(db_item)

    async def list_diaries(self, session: AsyncSession, month_text: str) -> List[DiaryRead]:
        """读取指定月份的日记列表。"""
        year, month = month_text.split("-", 1)
        prefix = "{}-{}".format(year, month)
        stmt = (
            select(DiaryORM)
            .where(DiaryORM.user_id == DEFAULT_USER_ID)
            .where(DiaryORM.date.like("{}%".format(prefix)))
            .order_by(DiaryORM.date.desc())
        )
        result = await session.execute(stmt)
        return [_to_diary_read(item) for item in result.scalars().all()]

    async def scheduled_fill_missing_diary(self) -> None:
        return None

    async def _get_diary(self, session: AsyncSession, diary_date: date):
        stmt = (
            select(DiaryORM)
            .where(DiaryORM.user_id == DEFAULT_USER_ID)
            .where(DiaryORM.date == diary_date.isoformat())
        )
        result = await session.execute(stmt)
        return result.scalar_one_or_none()

    async def _build_raw_content(self, session: AsyncSession, diary_date: date) -> str:
        """优先使用当天 diary 类型消息作为日记素材来源。"""
        existing = await self._get_diary(session, diary_date)
        if existing is not None and existing.raw_content.strip():
            return existing.raw_content

        prefix = diary_date.isoformat()
        stmt = (
            select(MessageORM)
            .where(MessageORM.user_id == DEFAULT_USER_ID)
            .where(MessageORM.msg_type == "diary")
            .where(MessageORM.created_at.like("{}%".format(prefix)))
            .order_by(MessageORM.created_at.asc())
        )
        result = await session.execute(stmt)
        texts = [item.content for item in result.scalars().all() if item.content.strip()]
        if texts:
            return "；".join(texts)
        return "今天还没有专门记录过，但这一天应该也有值得留住的细节。"

    async def _upsert_mood_log(
        self,
        session: AsyncSession,
        diary_date: date,
        mood_tag: str,
        mood_score: int,
    ) -> None:
        stmt = select(MoodLogORM).where(MoodLogORM.date == diary_date.isoformat())
        stmt = stmt.where(MoodLogORM.user_id == DEFAULT_USER_ID)
        result = await session.execute(stmt)
        item = result.scalar_one_or_none()
        note = "这一天的情绪底色更接近“{}”。".format(mood_tag)
        if item is None:
            item = MoodLogORM(
                id="mood_{}".format(uuid4().hex),
                user_id=DEFAULT_USER_ID,
                date=diary_date.isoformat(),
                score=mood_score,
                tag=mood_tag,
                note=note,
            )
            session.add(item)
            return
        item.score = mood_score
        item.tag = mood_tag
        item.note = note


def _parse_date(text: str) -> date:
    return datetime.strptime(text, "%Y-%m-%d").date()


def _to_diary_read(item: DiaryORM) -> DiaryRead:
    return DiaryRead(
        id=item.id,
        date=item.date,
        raw_content=item.raw_content,
        polished_content=item.polished_content,
        mood_tag=item.mood_tag or "",
        mood_score=item.mood_score or 3,
        style=item.style or "default",
        created_at=item.created_at.isoformat() if item.created_at else None,
    )
