from typing import Optional

from pydantic import BaseModel, ConfigDict, Field


class MemoryRead(BaseModel):
    model_config = ConfigDict(title="长期记忆条目")

    id: str = Field(..., description="记忆主键。")
    content: str = Field(..., description="记忆内容。")
    category: Optional[str] = Field(default=None, description="记忆类别。")
    importance: int = Field(default=2, description="重要程度，默认 2。")
    active: bool = Field(default=True, description="是否处于启用状态。")
    created_at: Optional[str] = Field(default=None, description="创建时间。")
