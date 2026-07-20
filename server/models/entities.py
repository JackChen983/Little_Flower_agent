from sqlalchemy import Column, DateTime, Integer, String, Text
from sqlalchemy.orm import declarative_base
from sqlalchemy.sql import func


Base = declarative_base()
DEFAULT_USER_ID = 1


"""数据库 ORM 模型定义：消息、日记、计划、情绪、记忆和画像。"""


class UserORM(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True)
    nickname = Column(String, nullable=False, default="默认用户")
    created_at = Column(DateTime, nullable=False, server_default=func.now())


class ChatSessionORM(Base):
    __tablename__ = "chat_sessions"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    title = Column(String, nullable=False, default="新的聊天")
    preview = Column(Text)
    message_count = Column(Integer, nullable=False, default=0)
    created_at = Column(DateTime, nullable=False, server_default=func.now())
    updated_at = Column(
        DateTime,
        nullable=False,
        server_default=func.now(),
        onupdate=func.now(),
    )


class MessageORM(Base):
    __tablename__ = "messages"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    session_id = Column(String, nullable=False, default="session-default", index=True)
    role = Column(String, nullable=False)
    content = Column(Text, nullable=False)
    msg_type = Column(String, nullable=False, default="chat")
    status = Column(String, nullable=False, default="done")
    plan_card_json = Column(Text)
    created_at = Column(DateTime, nullable=False, server_default=func.now())


class DiaryORM(Base):
    __tablename__ = "diaries"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    date = Column(String, nullable=False, unique=True, index=True)
    raw_content = Column(Text, nullable=False)
    polished_content = Column(Text, nullable=False)
    mood_tag = Column(String)
    mood_score = Column(Integer)
    style = Column(String, nullable=False, default="default")
    created_at = Column(DateTime, nullable=False, server_default=func.now())


class PlanORM(Base):
    __tablename__ = "plans"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    title = Column(String, nullable=False)
    detail = Column(Text)
    scheduled_time = Column(String, nullable=False, index=True)
    priority = Column(Integer, nullable=False, default=2)
    status = Column(String, nullable=False, default="pending")
    source_msg_id = Column(String)
    notify_enabled = Column(Integer, nullable=False, default=1)
    created_at = Column(DateTime, nullable=False, server_default=func.now())


class MoodLogORM(Base):
    __tablename__ = "mood_logs"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    date = Column(String, nullable=False, unique=True, index=True)
    score = Column(Integer, nullable=False)
    tag = Column(String)
    note = Column(Text)


class MemoryORM(Base):
    __tablename__ = "memories"

    id = Column(String, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, index=True)
    content = Column(Text, nullable=False)
    category = Column(String)
    importance = Column(Integer, nullable=False, default=2)
    active = Column(Integer, nullable=False, default=1)
    created_at = Column(DateTime, nullable=False, server_default=func.now())


class ProfileORM(Base):
    __tablename__ = "profile"

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, nullable=False, default=DEFAULT_USER_ID, unique=True, index=True)
    summary = Column(Text)
    updated_at = Column(DateTime, nullable=False, server_default=func.now(), onupdate=func.now())
