from typing import List

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from api.deps import protected_db
from schemas.diary import (
    DiaryGenerateRequest,
    DiaryMaterialUpsertRequest,
    DiaryRead,
    DiaryRegenerateRequest,
)
from services.diary_service import DiaryService


router = APIRouter()


@router.post(
    "/diary/material",
    response_model=DiaryRead,
    summary="写入日记素材",
    description="为指定日期追加一条原始素材，便于后续生成完整日记。",
    response_description="Successful Response（请求成功，返回更新后的日记草稿）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def upsert_diary_material(
    payload: DiaryMaterialUpsertRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await DiaryService().add_material(session, payload.date, payload.material)


@router.post(
    "/diary/generate",
    response_model=DiaryRead,
    summary="生成日记",
    description="根据指定日期收集到的碎片素材，生成一篇完整日记。",
    response_description="Successful Response（请求成功，返回生成后的日记）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def generate_diary(
    payload: DiaryGenerateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await DiaryService().generate_diary(session, payload.date)


@router.post(
    "/diary/regenerate",
    response_model=DiaryRead,
    summary="重写日记",
    description="在保留原始事实的前提下，按指定风格重新整理日记内容。",
    response_description="Successful Response（请求成功，返回重写后的日记）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def regenerate_diary(
    payload: DiaryRegenerateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await DiaryService().regenerate_diary(
        session,
        payload.date,
        payload.style,
    )


@router.get(
    "/diary/list",
    response_model=List[DiaryRead],
    summary="获取月度日记列表",
    description="按月份读取已有日记列表，月份格式为 YYYY-MM。",
    response_description="Successful Response（请求成功，返回当月日记列表）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def list_diaries(
    month: str = Query(..., description="格式：YYYY-MM"),
    session: AsyncSession = Depends(protected_db),
):
    return await DiaryService().list_diaries(session, month)
