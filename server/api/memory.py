from typing import List

from fastapi import APIRouter, Depends
from sqlalchemy.ext.asyncio import AsyncSession

from api.deps import protected_db
from schemas.memory import MemoryRead
from services.memory_service import MemoryService


router = APIRouter()


@router.get(
    "/memory/list",
    response_model=List[MemoryRead],
    summary="获取长期记忆列表",
    description="读取当前启用中的长期记忆，用于设置页和聊天上下文展示。",
    response_description="Successful Response（请求成功，返回长期记忆列表）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def list_memories(session: AsyncSession = Depends(protected_db)):
    return await MemoryService().list_memories(session)


@router.delete(
    "/memory/{memory_id}",
    summary="删除长期记忆",
    description="按 ID 软删除一条长期记忆，并同步删除对应向量索引。",
    response_description="Successful Response（请求成功，返回删除结果）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def delete_memory(
    memory_id: str,
    session: AsyncSession = Depends(protected_db),
):
    await MemoryService().delete_memory(session, memory_id)
    return {"deleted": True, "id": memory_id}
