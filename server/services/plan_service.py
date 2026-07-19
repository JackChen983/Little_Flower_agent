from datetime import datetime
from typing import List, Optional
from uuid import uuid4

from fastapi import HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from core.llm import get_llm_client
from core.prompts import PLAN_PARSE_PROMPT
from models.entities import DEFAULT_USER_ID, PlanORM
from schemas.plan import (
    PlanCreateRequest,
    PlanDeleteResponse,
    PlanMutationResponse,
    PlanParseResponse,
    PlanRead,
    PlanUpdateRequest,
)


"""计划服务：负责自然语言解析、计划列表查询和状态更新。"""


class PlanService:
    def __init__(self) -> None:
        self.llm = get_llm_client()

    async def parse_plans(
        self,
        session: AsyncSession,
        content: str,
    ) -> PlanParseResponse:
        """把一段自然语言拆成结构化计划，但先只返回建议卡片。"""
        payload = await self.llm.chat_json(
            [
                {
                    "role": "system",
                    "content": "{} 当前时间：{}".format(
                        PLAN_PARSE_PROMPT,
                        datetime.now().strftime("%Y-%m-%d %H:%M"),
                    ),
                },
                {"role": "user", "content": content},
            ],
            use_lite=True,
        )
        plan_items = []
        for item in payload.get("plans", []):
            plan = PlanRead(
                id=item.get("id") or "plan_{}".format(uuid4().hex),
                title=item.get("title", "待办事项"),
                detail=item.get("detail"),
                scheduled_time=item.get(
                    "scheduled_time",
                    datetime.now().strftime("%Y-%m-%dT%H:%M"),
                ),
                priority=int(item.get("priority", 2)),
                status="pending",
                source_msg_id=None,
                notify_enabled=True,
                created_at=None,
            )
            plan_items.append(plan)
        return PlanParseResponse(
            plans=plan_items,
            reply=payload.get("reply", "我先帮你拆了一版，看看哪几步最适合现在开始。"),
        )

    async def list_plans(self, session: AsyncSession, date_text: str) -> List[PlanRead]:
        """按日期下限筛选计划时间线。"""
        stmt = (
            select(PlanORM)
            .where(PlanORM.user_id == DEFAULT_USER_ID)
            .order_by(PlanORM.scheduled_time.asc())
        )
        if date_text:
            stmt = stmt.where(PlanORM.scheduled_time >= "{}T00:00".format(date_text))
        result = await session.execute(stmt)
        return [_to_plan_read(item) for item in result.scalars().all()]

    async def create_plan(
        self,
        session: AsyncSession,
        payload: PlanCreateRequest,
    ) -> PlanRead:
        """新建一条计划，并返回结构化计划结果。"""
        item = PlanORM(
            id="plan_{}".format(uuid4().hex),
            user_id=DEFAULT_USER_ID,
            title=payload.title.strip(),
            detail=_normalize_detail(payload.detail),
            scheduled_time=payload.scheduled_time,
            priority=max(1, min(int(payload.priority), 3)),
            status="pending",
            source_msg_id=None,
            notify_enabled=1 if payload.notify_enabled else 0,
        )
        session.add(item)
        await session.commit()
        await session.refresh(item)
        return _to_plan_read(item)

    async def update_plan(
        self,
        session: AsyncSession,
        plan_id: str,
        payload: PlanUpdateRequest,
    ) -> PlanRead:
        """完整更新一条计划的标题、时间、状态和提醒设置。"""
        item = await self._get_plan_or_404(session, plan_id)
        item.title = payload.title.strip()
        item.detail = _normalize_detail(payload.detail)
        item.scheduled_time = payload.scheduled_time
        item.priority = max(1, min(int(payload.priority), 3))
        item.status = payload.status
        item.notify_enabled = 1 if payload.notify_enabled else 0
        await session.commit()
        await session.refresh(item)
        return _to_plan_read(item)

    async def patch_plan(
        self,
        session: AsyncSession,
        plan_id: str,
        status_text: Optional[str] = None,
        notify_enabled: Optional[bool] = None,
    ) -> PlanMutationResponse:
        """局部更新计划状态或提醒开关，并返回一段前端可展示的反馈语。"""
        item = await self._get_plan_or_404(session, plan_id)
        reply = "{} 已经帮你更新好了。".format(item.title)
        if status_text is not None:
            item.status = status_text
            reply = _feedback_for_plan(item.title, status_text)
        if notify_enabled is not None:
            item.notify_enabled = 1 if notify_enabled else 0
            reply = _feedback_for_notify(item.title, notify_enabled)

        if status_text is None and notify_enabled is None:
            raise HTTPException(status_code=400, detail="没有收到可更新的字段。")

        await session.commit()
        await session.refresh(item)
        return PlanMutationResponse(
            plan=_to_plan_read(item),
            reply=reply,
        )

    async def delete_plan(
        self,
        session: AsyncSession,
        plan_id: str,
    ) -> PlanDeleteResponse:
        """删除一条计划。"""
        item = await self._get_plan_or_404(session, plan_id)
        title = item.title
        await session.delete(item)
        await session.commit()
        return PlanDeleteResponse(
            success=True,
            message="{} 已经从计划里移除了。".format(title),
        )

    async def _get_plan_or_404(
        self,
        session: AsyncSession,
        plan_id: str,
    ) -> PlanORM:
        stmt = (
            select(PlanORM)
            .where(PlanORM.user_id == DEFAULT_USER_ID)
            .where(PlanORM.id == plan_id)
        )
        result = await session.execute(stmt)
        item = result.scalar_one_or_none()
        if item is None:
            raise HTTPException(status_code=404, detail="Plan not found.")
        return item


def _feedback_for_plan(title: str, status_text: str) -> str:
    if status_text == "done":
        return "{} 完成啦，这一下真的往前走了一步。".format(title)
    if status_text == "cancelled":
        return "{} 先放下也没关系，之后还能再捡起来。".format(title)
    return "{} 的状态我已经替你更新了。".format(title)


def _feedback_for_notify(title: str, notify_enabled: bool) -> str:
    if notify_enabled:
        return "{} 的提醒已经打开了，到点我会记得提醒你。".format(title)
    return "{} 的提醒已经关闭了，先让它安静待着。".format(title)


def _normalize_detail(detail: Optional[str]) -> Optional[str]:
    normalized = (detail or "").strip()
    return normalized or None


def _to_plan_read(item: PlanORM) -> PlanRead:
    return PlanRead(
        id=item.id,
        title=item.title,
        detail=item.detail,
        scheduled_time=item.scheduled_time,
        priority=item.priority,
        status=item.status,
        source_msg_id=item.source_msg_id,
        notify_enabled=bool(item.notify_enabled),
        created_at=item.created_at.isoformat() if item.created_at else None,
    )
