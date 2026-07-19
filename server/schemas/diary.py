from typing import Optional

from pydantic import BaseModel, ConfigDict, Field


class DiaryGenerateRequest(BaseModel):
    model_config = ConfigDict(title="日记生成请求")

    date: str = Field(..., description="需要生成日记的日期，格式为 YYYY-MM-DD。")


class DiaryMaterialUpsertRequest(BaseModel):
    model_config = ConfigDict(title="日记素材写入请求")

    date: str = Field(..., description="需要写入素材的日期，格式为 YYYY-MM-DD。")
    material: str = Field(..., description="补充给这一天的原始素材内容。")


class DiaryRegenerateRequest(BaseModel):
    model_config = ConfigDict(title="日记重写请求")

    date: str = Field(..., description="需要重写日记的日期，格式为 YYYY-MM-DD。")
    style: str = Field(..., description="重写风格，如 concise、delicate、personal。")


class DiaryRead(BaseModel):
    model_config = ConfigDict(title="日记详情")

    id: str = Field(..., description="日记主键。")
    date: str = Field(..., description="日记日期，格式为 YYYY-MM-DD。")
    raw_content: str = Field(..., description="原始碎片素材。")
    polished_content: str = Field(..., description="润色后的日记正文。")
    mood_tag: str = Field(..., description="提炼后的情绪标签。")
    mood_score: int = Field(..., description="情绪分值，范围 1 到 5。")
    style: str = Field(..., description="当前日记文风。")
    created_at: Optional[str] = Field(default=None, description="创建时间。")
