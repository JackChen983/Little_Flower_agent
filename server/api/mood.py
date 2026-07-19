from typing import List

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from api.deps import protected_db
from schemas.mood import MoodLogRead
from services.mood_service import MoodService


router = APIRouter()


@router.get(
    "/mood/stats",
    response_model=List[MoodLogRead],
    summary="获取情绪统计",
    description="按最近若干天返回情绪曲线数据，默认查询最近 30 天。",
    response_description="Successful Response（请求成功，返回情绪统计数据）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def list_mood_stats(
    days: int = Query(30, ge=1, le=365, description="查询天数，范围 1 到 365。"),
    session: AsyncSession = Depends(protected_db),
):
    return await MoodService().list_stats(session, days)
