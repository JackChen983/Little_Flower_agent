from typing import AsyncGenerator

from fastapi import Depends
from sqlalchemy.ext.asyncio import AsyncSession

from core.security import verify_token
from db.database import get_db_session


"""路由依赖项：组合鉴权和数据库会话，供受保护接口复用。"""


async def protected_db(
    _: None = Depends(verify_token),
    session: AsyncSession = Depends(get_db_session),
) -> AsyncGenerator[AsyncSession, None]:
    yield session
