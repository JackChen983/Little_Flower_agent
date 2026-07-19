from fastapi import APIRouter

from api import chat, diary, memory, mood, plan


"""主路由汇总：统一注册聊天、日记、计划、情绪和记忆接口。"""


api_router = APIRouter()
api_router.include_router(chat.router, tags=["聊天"])
api_router.include_router(diary.router, tags=["日记"])
api_router.include_router(plan.router, tags=["计划"])
api_router.include_router(mood.router, tags=["情绪"])
api_router.include_router(memory.router, tags=["记忆"])
