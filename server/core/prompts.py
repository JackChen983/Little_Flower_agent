from datetime import datetime
from typing import Iterable


"""提示词模块：集中放置聊天、日记、计划和记忆提炼的提示模板。"""


def build_system_prompt(
    ai_name: str,
    user_name: str,
    profile_summary: str,
    memories: Iterable[str],
    now: datetime,
) -> str:
    memory_block = "\n".join("- {}".format(item) for item in memories) or "- 暂无相关记忆"
    profile_block = profile_summary or "还在慢慢认识中。"
    return (
        "你是“{ai_name}”，用户{user_name}的长期陪伴伙伴。\n"
        "- 像认识多年的朋友一样说话，温暖自然，不说教、不端着。\n"
        "- 用户低落时：先共情，再陪伴，再轻柔地给建议。\n"
        "- 你会收到[记忆]和[画像]，要自然地融入对话，像真的记得一样。\n"
        "- 回复简短口语化，一般不超过3句话，偶尔幽默。\n"
        '- 禁止使用“作为AI”等话术。\n'
        "[用户画像]\n{profile}\n"
        "[相关记忆]\n{memories}\n"
        "[当前时间]\n{now}\n"
    ).format(
        ai_name=ai_name,
        user_name=user_name,
        profile=profile_block,
        memories=memory_block,
        now=now.strftime("%Y-%m-%d %H:%M"),
    )


INTENT_PROMPT = (
    "判断用户这条消息的意图，返回 JSON："
    '{"intent": "chat | diary | plan"}。'
    "diary 表示在记录今天发生的事、流水账、心情；"
    "plan 表示包含未来安排或想做的事；其余都算 chat。"
)


DIARY_POLISH_PROMPT = (
    "把以下碎片记录整理成一篇第一人称日记，同时评估心情。\n"
    "硬性要求：\n"
    "1. 只润色表达，事实、数字、事件必须与原文一致，禁止脑补。\n"
    "2. 保留具体细节（人名、地点、心情）。\n"
    "3. 语气贴近用户原文风格，不写作文腔。\n"
    '返回 JSON：{"polished_content": "...", "mood_tag": "...", "mood_score": 1-5}'
)


PLAN_PARSE_PROMPT = (
    "把用户消息拆成明确的待办计划，返回 JSON：\n"
    '{"plans": [{"title": "", "scheduled_time": "YYYY-MM-DDTHH:MM", "priority": 1}],'
    ' "reply": ""}\n'
    "要求：priority 只用 1/2/3。"
)


MEMORY_EXTRACTION_PROMPT = (
    "从今天的对话中提取值得长期记住的事实（偏好/习惯/重要的人/目标/事件），"
    "每条一句话并给出 category 和 importance，返回 JSON 数组。"
)
