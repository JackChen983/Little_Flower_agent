import asyncio
import hashlib
import json
import math
import re
from datetime import datetime, timedelta
from typing import AsyncIterator, Dict, Iterable, List, Optional

from core.config import get_settings

try:
    from openai import APIConnectionError, APIStatusError, APITimeoutError, AsyncOpenAI, AuthenticationError, RateLimitError
except Exception:  # pragma: no cover - optional dependency at scaffold time
    AsyncOpenAI = None
    AuthenticationError = Exception
    APIConnectionError = Exception
    APITimeoutError = Exception
    APIStatusError = Exception
    RateLimitError = Exception


"""大模型访问层：有真实 key 时走 OpenAI 兼容接口，没有时退回本地 mock。"""


class LLMRequestError(Exception):
    """对上层暴露统一的大模型请求异常，便于路由层转成用户可读信息。"""

    def __init__(self, message: str) -> None:
        super().__init__(message)
        self.message = message


class LLMClient:
    def __init__(self) -> None:
        self.settings = get_settings()
        self._client = None
        if AsyncOpenAI is not None and self.settings.llm_api_key:
            self._client = AsyncOpenAI(
                api_key=self.settings.llm_api_key,
                base_url=self.settings.llm_base_url,
            )

    async def chat_stream(
        self,
        messages: List[Dict[str, str]],
        use_lite: bool = False,
    ) -> AsyncIterator[str]:
        """流式聊天接口，供 `/api/chat/stream` 直接复用。"""
        if self._client is not None:
            model = self.settings.lite_model if use_lite else self.settings.main_model
            try:
                stream = await self._client.chat.completions.create(
                    model=model,
                    messages=messages,
                    stream=True,
                    temperature=0.8,
                )
                async for chunk in stream:
                    delta = chunk.choices[0].delta.content or ""
                    if delta:
                        yield delta
                return
            except Exception as error:
                raise self._translate_error(error)

        reply = self._mock_reply(messages)
        for chunk in self._chunk_text(reply, 10):
            await asyncio.sleep(0.03)
            yield chunk

    async def chat_json(
        self,
        messages: List[Dict[str, str]],
        use_lite: bool = True,
    ) -> Dict:
        """结构化 JSON 输出接口，主要服务于意图判断和计划/日记整理。"""
        if self._client is not None:
            model = self.settings.lite_model if use_lite else self.settings.main_model
            try:
                response = await self._client.chat.completions.create(
                    model=model,
                    messages=messages,
                    response_format={"type": "json_object"},
                    temperature=0.2,
                )
                content = response.choices[0].message.content or "{}"
                try:
                    return json.loads(content)
                except json.JSONDecodeError:
                    return {}
            except Exception as error:
                raise self._translate_error(error)

        joined = "\n".join(message.get("content", "") for message in messages)
        if "intent" in joined:
            return {"intent": self._mock_intent(self._last_user_text(messages))}
        if "polished_content" in joined and "mood_score" in joined:
            return self._mock_diary_payload(self._last_user_text(messages))
        if '"plans"' in joined or "拆成明确的待办计划" in joined:
            return self._mock_plan_payload(self._last_user_text(messages))
        if "返回 JSON 数组" in joined and "importance" in joined:
            return {"items": []}
        return {}

    async def embed(self, texts: Iterable[str]) -> List[List[float]]:
        """生成向量，用于长期记忆的检索。"""
        values = list(texts)
        if self._client is not None and self.settings.embedding_provider == "api":
            try:
                response = await self._client.embeddings.create(
                    model=self.settings.embedding_model,
                    input=values,
                )
                return [item.embedding for item in response.data]
            except Exception as error:
                raise self._translate_error(error)
        return [self._hash_embedding(item) for item in values]

    def _mock_reply(self, messages: List[Dict[str, str]]) -> str:
        """本地占位回复，方便无密钥时也能跑通接口联调。"""
        latest = self._last_user_text(messages)
        if not latest:
            return "我在，慢慢说就行。"
        if any(word in latest for word in ["累", "烦", "焦虑", "崩"]):
            return "听起来这一下确实压得你有点紧。我们先别急着把全部问题摊开，先说最卡你的那一小块。"
        if any(word in latest for word in ["周报", "待办", "安排", "明天", "计划"]):
            return "我听见了，这件事可以慢慢拆开。你先把脑子里的那团线丢给我，我陪你一段一段理。"
        return "我在听。你可以接着往下说，我会顺着你的节奏陪着聊。"

    def _mock_intent(self, text: str) -> str:
        if any(word in text for word in ["明天", "后天", "周", "安排", "计划", "待办", "提醒"]):
            return "plan"
        if any(word in text for word in ["今天", "刚刚", "下午", "晚上", "心情", "记一下", "发生了"]):
            return "diary"
        return "chat"

    def _mock_diary_payload(self, raw_text: str) -> Dict:
        mood_tag = "平稳"
        mood_score = 3
        if any(word in raw_text for word in ["累", "烦", "焦虑"]):
            mood_tag = "有点撑着"
            mood_score = 2
        elif any(word in raw_text for word in ["轻松", "开心", "顺利"]):
            mood_tag = "轻松"
            mood_score = 4

        polished = (
            "今天先把这些片段留住：{raw}。回头看时，会发现自己其实已经把很多细碎的感受认真接住了。"
        ).format(raw=raw_text or "这一天有些零碎，但还是过下来了")
        return {
            "polished_content": polished,
            "mood_tag": mood_tag,
            "mood_score": mood_score,
        }

    def _mock_plan_payload(self, raw_text: str) -> Dict:
        now = datetime.now().replace(second=0, microsecond=0)
        plans = []
        for chunk in re.split(r"[，,。；;]\s*", raw_text):
            item = chunk.strip()
            if not item:
                continue
            scheduled_time = now
            hour_match = re.search(r"(\d{1,2})点", item)
            if "明天" in item:
                scheduled_time = scheduled_time + timedelta(days=1)
            if hour_match:
                hour = int(hour_match.group(1))
                scheduled_time = scheduled_time.replace(hour=hour, minute=0)
            title = re.sub(r"(今天|明天|上午|下午|晚上|\d{1,2}点)", "", item).strip() or item
            plans.append(
                {
                    "title": title,
                    "scheduled_time": scheduled_time.strftime("%Y-%m-%dT%H:%M"),
                    "priority": 1 if "周报" in title or "电话" in title else 2,
                }
            )
        if not plans:
            plans.append(
                {
                    "title": raw_text or "待办事项",
                    "scheduled_time": now.strftime("%Y-%m-%dT%H:%M"),
                    "priority": 2,
                }
            )
        return {
            "plans": plans,
            "reply": "记好啦，我先替你把它们落成几条可执行的小计划。",
        }

    def _last_user_text(self, messages: List[Dict[str, str]]) -> str:
        for message in reversed(messages):
            if message.get("role") == "user":
                return message.get("content", "")
        return ""

    def _chunk_text(self, text: str, size: int) -> List[str]:
        chunks = []
        for index in range(0, len(text), size):
            chunks.append(text[index : index + size])
        return chunks

    def _hash_embedding(self, text: str) -> List[float]:
        digest = hashlib.sha256(text.encode("utf-8")).digest()
        values = []
        for index in range(0, 32, 2):
            chunk = digest[index : index + 2]
            number = int.from_bytes(chunk, byteorder="big", signed=False)
            values.append((number / 65535.0) * 2 - 1)
        norm = math.sqrt(sum(item * item for item in values)) or 1.0
        return [item / norm for item in values]

    def _translate_error(self, error: Exception) -> LLMRequestError:
        if isinstance(error, AuthenticationError):
            return LLMRequestError("大模型鉴权失败，请检查 DeepSeek API Key 是否正确。")
        if isinstance(error, RateLimitError):
            return LLMRequestError("大模型请求过于频繁，稍等片刻再试。")
        if isinstance(error, APITimeoutError):
            return LLMRequestError("大模型响应超时了，可以稍后重试一次。")
        if isinstance(error, APIConnectionError):
            return LLMRequestError("大模型服务连接失败，请检查网络或服务地址。")
        if isinstance(error, APIStatusError):
            return LLMRequestError("大模型服务返回异常状态：{}。".format(error.status_code))
        return LLMRequestError("大模型调用失败：{}。".format(error))


_client_instance = None


def get_llm_client() -> LLMClient:
    global _client_instance
    if _client_instance is None:
        _client_instance = LLMClient()
    return _client_instance
