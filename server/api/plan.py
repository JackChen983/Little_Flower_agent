from typing import List

from fastapi import APIRouter, Depends, Query
from sqlalchemy.ext.asyncio import AsyncSession

from api.deps import protected_db
from schemas.plan import (
    PlanCreateRequest,
    PlanDeleteResponse,
    PlanMutationResponse,
    PlanParseRequest,
    PlanParseResponse,
    PlanPatchRequest,
    PlanRead,
    PlanUpdateRequest,
)
from services.plan_service import PlanService


router = APIRouter()


@router.post(
    "/plan/parse",
    response_model=PlanParseResponse,
    summary="解析计划",
    description="把用户的自然语言内容拆解成多个结构化计划条目。",
    response_description="Successful Response（请求成功，返回拆解后的计划列表）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def parse_plan(
    payload: PlanParseRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().parse_plans(session, payload.content)


@router.get(
    "/plan/list",
    response_model=List[PlanRead],
    summary="获取计划列表",
    description="按日期筛选计划时间线；不传日期时返回全部计划。",
    response_description="Successful Response（请求成功，返回计划列表）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def list_plans(
    date: str = Query(None, description="筛选日期，格式为 YYYY-MM-DD。"),
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().list_plans(session, date)


@router.post(
    "/plan/create",
    response_model=PlanRead,
    summary="新建计划",
    description="创建一条新的计划条目，并返回写入后的完整结果。",
    response_description="Successful Response（请求成功，返回创建后的计划）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def create_plan(
    payload: PlanCreateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().create_plan(session, payload)


@router.put(
    "/plan/{plan_id}",
    response_model=PlanRead,
    summary="编辑计划",
    description="完整更新计划的标题、说明、时间、状态和提醒开关。",
    response_description="Successful Response（请求成功，返回更新后的计划）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def update_plan(
    plan_id: str,
    payload: PlanUpdateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().update_plan(session, plan_id, payload)


@router.patch(
    "/plan/{plan_id}",
    response_model=PlanMutationResponse,
    summary="局部更新计划",
    description="局部更新某条计划的状态或提醒开关，并返回陪伴式反馈语。",
    response_description="Successful Response（请求成功，返回更新结果）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def patch_plan(
    plan_id: str,
    payload: PlanPatchRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().patch_plan(
        session,
        plan_id,
        status_text=payload.status,
        notify_enabled=payload.notify_enabled,
    )


@router.delete(
    "/plan/{plan_id}",
    response_model=PlanDeleteResponse,
    summary="删除计划",
    description="删除一条计划，返回删除结果说明。",
    response_description="Successful Response（请求成功，返回删除结果）",
)
async def delete_plan(
    plan_id: str,
    session: AsyncSession = Depends(protected_db),
):
    return await PlanService().delete_plan(session, plan_id)
