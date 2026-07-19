from apscheduler.schedulers.asyncio import AsyncIOScheduler

from core.config import get_settings
from services.diary_service import DiaryService
from services.memory_service import MemoryService


"""定时任务调度器：负责日终记忆提炼和缺失日记补全的占位任务。"""


def build_scheduler() -> AsyncIOScheduler:
    settings = get_settings()
    scheduler = AsyncIOScheduler(timezone=settings.timezone)
    scheduler.add_job(
        MemoryService().scheduled_extract_memories,
        "cron",
        id="memory_extract",
        replace_existing=True,
        hour=settings.memory_extract_hour,
        minute=settings.memory_extract_minute,
    )
    scheduler.add_job(
        DiaryService().scheduled_fill_missing_diary,
        "cron",
        id="diary_fallback",
        replace_existing=True,
        hour=settings.diary_fallback_hour,
        minute=settings.diary_fallback_minute,
    )
    return scheduler


async def startup_scheduler(scheduler: AsyncIOScheduler) -> None:
    if not scheduler.running:
        scheduler.start()


async def shutdown_scheduler(scheduler: AsyncIOScheduler) -> None:
    if scheduler.running:
        scheduler.shutdown(wait=False)
