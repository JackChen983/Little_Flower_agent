from datetime import datetime, timedelta
from typing import List

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from models.entities import DEFAULT_USER_ID, MoodLogORM
from schemas.mood import MoodLogRead


"""情绪服务：提供日记衍生的情绪统计查询能力。"""


class MoodService:
    async def list_stats(self, session: AsyncSession, days: int) -> List[MoodLogRead]:
        """读取最近 N 天的情绪走势数据。"""
        start = (datetime.now() - timedelta(days=days - 1)).date().isoformat()
        stmt = (
            select(MoodLogORM)
            .where(MoodLogORM.user_id == DEFAULT_USER_ID)
            .where(MoodLogORM.date >= start)
            .order_by(MoodLogORM.date.asc())
        )
        result = await session.execute(stmt)
        return [_to_mood_read(item) for item in result.scalars().all()]


def _to_mood_read(item: MoodLogORM) -> MoodLogRead:
    return MoodLogRead(
        id=item.id,
        date=item.date,
        score=item.score,
        tag=item.tag,
        note=item.note,
    )
