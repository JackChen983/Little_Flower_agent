import json
from typing import List

from fastapi import APIRouter, Depends
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession

from api.deps import protected_db
from core.llm import LLMRequestError
from schemas.chat import (
    ChatMessageRead,
    ChatMessageSyncRequest,
    ChatSessionCreateRequest,
    ChatSessionDeleteResponse,
    ChatSessionRead,
    ChatSessionUpdateRequest,
    ChatStreamRequest,
)
from services.chat_service import ChatService


router = APIRouter()


@router.get(
    "/chat/sessions",
    response_model=List[ChatSessionRead],
    summary="获取聊天会话列表",
    description="读取当前用户的聊天会话摘要列表，按最近更新时间倒序返回。",
    response_description="Successful Response（请求成功，返回会话摘要列表）",
)
async def list_chat_sessions(
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().list_sessions(session)


@router.post(
    "/chat/sessions",
    response_model=ChatSessionRead,
    summary="新建聊天会话",
    description="创建一个新的聊天会话；前端也可以主动传入本地会话 ID 做对齐。",
    response_description="Successful Response（请求成功，返回新建后的会话摘要）",
)
async def create_chat_session(
    payload: ChatSessionCreateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().create_session(session, payload)


@router.get(
    "/chat/sessions/{session_id}/messages",
    response_model=List[ChatMessageRead],
    summary="获取会话消息列表",
    description="按时间正序返回某个聊天会话里的已保存消息。",
    response_description="Successful Response（请求成功，返回会话消息列表）",
)
async def list_chat_messages(
    session_id: str,
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().list_messages(session, session_id)


@router.put(
    "/chat/sessions/{session_id}/messages",
    response_model=List[ChatMessageRead],
    summary="同步会话消息列表",
    description="用前端当前完整消息列表覆盖保存某个会话，便于计划卡、反馈消息和状态一并持久化。",
    response_description="Successful Response（请求成功，返回最新保存后的会话消息列表）",
)
async def sync_chat_messages(
    session_id: str,
    payload: ChatMessageSyncRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().sync_messages(session, session_id, payload)


@router.patch(
    "/chat/sessions/{session_id}",
    response_model=ChatSessionRead,
    summary="更新聊天会话",
    description="更新会话标题、预览文本或消息数量，用于会话列表同步。",
    response_description="Successful Response（请求成功，返回更新后的会话摘要）",
)
async def update_chat_session(
    session_id: str,
    payload: ChatSessionUpdateRequest,
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().update_session(
        session,
        session_id,
        title=payload.title,
        preview=payload.preview,
        message_count=payload.message_count,
    )


@router.post(
    "/chat/sessions/{session_id}/clear",
    response_model=ChatSessionRead,
    summary="清空聊天会话",
    description="删除会话里的全部消息，并把会话摘要恢复成空白初始状态。",
    response_description="Successful Response（请求成功，返回清空后的会话摘要）",
)
async def clear_chat_session(
    session_id: str,
    session: AsyncSession = Depends(protected_db),
):
    return await ChatService().clear_session(session, session_id)


@router.delete(
    "/chat/sessions/{session_id}",
    response_model=ChatSessionDeleteResponse,
    summary="删除聊天会话",
    description="删除某个聊天会话及其关联消息。",
    response_description="Successful Response（请求成功，返回删除结果）",
)
async def delete_chat_session(
    session_id: str,
    session: AsyncSession = Depends(protected_db),
):
    await ChatService().delete_session(session, session_id)
    return ChatSessionDeleteResponse(deleted=True, id=session_id)


@router.post(
    "/chat/stream",
    summary="流式聊天回复",
    description="接收用户消息，并按 SSE 文本流逐段返回 AI 回复内容。",
    response_description="Successful Response（请求成功，返回流式聊天结果）",
    responses={
        422: {
            "description": "Validation Error（请求参数校验失败）",
        },
    },
)
async def chat_stream(
    payload: ChatStreamRequest,
    session: AsyncSession = Depends(protected_db),
):
    service = ChatService()

    async def event_stream():
        try:
            async for item in service.stream_chat(session, payload):
                yield "data: {}\n\n".format(json.dumps(item, ensure_ascii=False))
        except LLMRequestError as error:
            yield "data: {}\n\n".format(
                json.dumps(
                    {"error": error.message, "done": True},
                    ensure_ascii=False,
                )
            )
        except Exception:
            yield "data: {}\n\n".format(
                json.dumps(
                    {"error": "聊天服务暂时不可用，请稍后再试。", "done": True},
                    ensure_ascii=False,
                )
            )

    return StreamingResponse(event_stream(), media_type="text/event-stream")
