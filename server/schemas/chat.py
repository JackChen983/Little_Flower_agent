from typing import List, Optional

from pydantic import BaseModel, ConfigDict, Field


class ChatStreamRequest(BaseModel):
    model_config = ConfigDict(title="聊天流式请求")

    session_id: Optional[str] = Field(
        default=None,
        description="前端会话 ID，用于隔离不同聊天会话的上下文。",
    )
    content: str = Field(..., description="用户本次输入的聊天内容。")
    history_hint: Optional[str] = Field(
        default=None,
        description="可选的历史摘要提示，前端需要时可附带。",
    )
    mode_hint: Optional[str] = Field(
        default=None,
        description="可选的模式提示，如 chat、diary、plan。",
    )


class ChatSessionCreateRequest(BaseModel):
    model_config = ConfigDict(title="新建聊天会话请求")

    session_id: Optional[str] = Field(
        default=None,
        description="前端可选地自带一个会话 ID，便于本地与后端对齐。",
    )
    title: Optional[str] = Field(
        default=None,
        description="会话标题；不传时由后端给默认值。",
    )


class ChatSessionUpdateRequest(BaseModel):
    model_config = ConfigDict(title="更新聊天会话请求")

    title: Optional[str] = Field(default=None, description="更新会话标题。")
    preview: Optional[str] = Field(default=None, description="更新会话预览文本。")
    message_count: Optional[int] = Field(
        default=None,
        description="更新当前会话消息数量，便于前端会话列表同步展示。",
    )


class ChatSessionRead(BaseModel):
    model_config = ConfigDict(title="聊天会话摘要")

    id: str = Field(..., description="会话 ID。")
    title: str = Field(..., description="会话标题。")
    preview: str = Field(default="", description="最近一条可展示预览。")
    message_count: int = Field(..., description="当前会话消息数量。")
    created_at: Optional[str] = Field(default=None, description="创建时间。")
    updated_at: Optional[str] = Field(default=None, description="最后更新时间。")


class ChatMessageRead(BaseModel):
    model_config = ConfigDict(title="聊天消息记录")

    id: str = Field(..., description="消息 ID。")
    session_id: str = Field(..., description="所属会话 ID。")
    role: str = Field(..., description="消息角色，如 user 或 assistant。")
    content: str = Field(..., description="消息文本内容。")
    msg_type: str = Field(..., description="消息业务类型，如 chat、diary、plan。")
    status: str = Field(default="done", description="消息状态，如 streaming、done、failed。")
    plan_card: Optional[dict] = Field(
        default=None,
        description="可选的计划卡结构数据，供前端还原计划建议消息。",
    )
    created_at: Optional[str] = Field(default=None, description="消息创建时间。")


class ChatMessageUpsertRequest(BaseModel):
    model_config = ConfigDict(title="同步聊天消息请求")

    id: str = Field(..., description="消息 ID。")
    role: str = Field(..., description="消息角色，如 user 或 assistant。")
    content: str = Field(default="", description="消息文本内容。")
    msg_type: str = Field(default="chat", description="消息业务类型。")
    status: str = Field(default="done", description="消息状态。")
    plan_card: Optional[dict] = Field(
        default=None,
        description="可选的计划卡结构数据。",
    )
    created_at: Optional[str] = Field(
        default=None,
        description="消息时间，使用 ISO 8601 字符串。",
    )


class ChatMessageSyncRequest(BaseModel):
    model_config = ConfigDict(title="同步整段会话消息请求")

    messages: List[ChatMessageUpsertRequest] = Field(
        default_factory=list,
        description="当前会话需要完整保存的消息列表。",
    )


class ChatSessionDeleteResponse(BaseModel):
    model_config = ConfigDict(title="删除聊天会话响应")

    deleted: bool = Field(..., description="是否删除成功。")
    id: str = Field(..., description="已删除会话 ID。")
