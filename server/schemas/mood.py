from typing import Optional

from pydantic import BaseModel, ConfigDict, Field


class MoodLogRead(BaseModel):
    model_config = ConfigDict(title="情绪统计条目")

    id: str = Field(..., description="情绪记录主键。")
    date: str = Field(..., description="日期，格式为 YYYY-MM-DD。")
    score: int = Field(..., description="情绪分值，范围 1 到 5。")
    tag: Optional[str] = Field(default=None, description="情绪标签。")
    note: Optional[str] = Field(default=None, description="备注说明。")
