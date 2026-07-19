import os
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path
from typing import List

from dotenv import load_dotenv


BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")


"""后端运行配置：集中读取环境变量，并生成带默认值的设置对象。"""


def _split_csv(value: str) -> List[str]:
    items = [item.strip() for item in value.split(",")]
    return [item for item in items if item]


@dataclass(frozen=True)
class Settings:
    app_name: str
    auth_token: str
    llm_base_url: str
    llm_api_key: str
    main_model: str
    lite_model: str
    embedding_model: str
    embedding_provider: str
    database_url: str
    chroma_path: str
    cors_origins: List[str]
    server_port: int
    timezone: str
    ai_name: str
    user_name: str
    memory_extract_hour: int
    memory_extract_minute: int
    diary_fallback_hour: int
    diary_fallback_minute: int


@lru_cache(maxsize=1)
def get_settings() -> Settings:
    data_dir = BASE_DIR / "data"
    chroma_dir = data_dir / "chroma"
    data_dir.mkdir(parents=True, exist_ok=True)
    chroma_dir.mkdir(parents=True, exist_ok=True)

    default_db = data_dir / "companion.db"
    cors_origins = _split_csv(os.getenv("CORS_ORIGINS", "*"))
    if not cors_origins:
        cors_origins = ["*"]

    return Settings(
        app_name=os.getenv("APP_NAME", "智能陪伴后端服务"),
        auth_token=os.getenv("AUTH_TOKEN", "companion-dev-token"),
        llm_base_url=os.getenv("LLM_BASE_URL", "https://api.deepseek.com"),
        llm_api_key=os.getenv("LLM_API_KEY", ""),
        main_model=os.getenv("MAIN_MODEL", "deepseek-chat"),
        lite_model=os.getenv("LITE_MODEL", "deepseek-chat"),
        embedding_model=os.getenv("EMBEDDING_MODEL", "text-embedding-3-small"),
        embedding_provider=os.getenv("EMBEDDING_PROVIDER", "local"),
        database_url=os.getenv(
            "DATABASE_URL",
            "sqlite+aiosqlite:///{}".format(default_db.as_posix()),
        ),
        chroma_path=os.getenv("CHROMA_PATH", str(chroma_dir)),
        cors_origins=cors_origins,
        server_port=int(os.getenv("SERVER_PORT", "8001")),
        timezone=os.getenv("TIMEZONE", "Asia/Shanghai"),
        ai_name=os.getenv("AI_NAME", "晚风"),
        user_name=os.getenv("USER_NAME", "你"),
        memory_extract_hour=int(os.getenv("MEMORY_EXTRACT_HOUR", "23")),
        memory_extract_minute=int(os.getenv("MEMORY_EXTRACT_MINUTE", "30")),
        diary_fallback_hour=int(os.getenv("DIARY_FALLBACK_HOUR", "23")),
        diary_fallback_minute=int(os.getenv("DIARY_FALLBACK_MINUTE", "50")),
    )
