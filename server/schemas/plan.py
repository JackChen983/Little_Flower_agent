from typing import List, Optional

from pydantic import BaseModel, ConfigDict, Field


class PlanParseRequest(BaseModel):
    model_config = ConfigDict(title="计划解析请求")

    content: str = Field(..., description="需要拆解成计划的自然语言内容。")


class PlanCreateRequest(BaseModel):
    model_config = ConfigDict(title="计划创建请求")

    title: str = Field(..., description="计划标题。")
    detail: Optional[str] = Field(default=None, description="计划补充说明。")
    scheduled_time: str = Field(..., description="计划时间，格式为 YYYY-MM-DDTHH:MM。")
    priority: int = Field(default=2, description="优先级，1 为最高。")
    notify_enabled: bool = Field(default=True, description="是否开启提醒。")


class PlanUpdateRequest(BaseModel):
    model_config = ConfigDict(title="计划编辑请求")

    title: str = Field(..., description="计划标题。")
    detail: Optional[str] = Field(default=None, description="计划补充说明。")
    scheduled_time: str = Field(..., description="计划时间，格式为 YYYY-MM-DDTHH:MM。")
    priority: int = Field(default=2, description="优先级，1 为最高。")
    status: str = Field(..., description="当前状态，如 pending、done、cancelled。")
    notify_enabled: bool = Field(default=True, description="是否开启提醒。")


class PlanPatchRequest(BaseModel):
    model_config = ConfigDict(title="计划局部更新请求")

    status: Optional[str] = Field(
        default=None,
        description="计划状态，如 pending、done、cancelled。",
    )
    notify_enabled: Optional[bool] = Field(
        default=None,
        description="是否开启提醒。",
    )


class PlanRead(BaseModel):
    model_config = ConfigDict(title="计划条目")

    id: str = Field(..., description="计划主键。")
    title: str = Field(..., description="计划标题。")
    detail: Optional[str] = Field(default=None, description="计划补充说明。")
    scheduled_time: str = Field(..., description="计划时间，格式为 YYYY-MM-DDTHH:MM。")
    priority: int = Field(..., description="优先级，1 为最高。")
    status: str = Field(..., description="当前状态。")
    source_msg_id: Optional[str] = Field(default=None, description="来源消息 ID。")
    notify_enabled: bool = Field(default=True, description="是否开启提醒。")
    created_at: Optional[str] = Field(default=None, description="创建时间。")


class PlanParseResponse(BaseModel):
    model_config = ConfigDict(title="计划解析结果")

    plans: List[PlanRead] = Field(..., description="拆解出的计划列表。")
    reply: str = Field(..., description="返回给前端展示的辅助回复。")


class PlanMutationResponse(BaseModel):
    model_config = ConfigDict(title="计划更新结果")

    plan: PlanRead = Field(..., description="更新后的计划条目。")
    reply: str = Field(..., description="可直接展示给用户的反馈语。")


class PlanDeleteResponse(BaseModel):
    model_config = ConfigDict(title="计划删除结果")

    success: bool = Field(..., description="是否删除成功。")
    message: str = Field(..., description="删除后的提示信息。")
