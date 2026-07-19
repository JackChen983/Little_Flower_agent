# 智能陪伴 App

当前仓库包含两部分：

- `lib/`：Flutter 前端
- `server/`：按后端开发文档搭起来的 FastAPI 后端骨架

## 前端

Flutter 端继续沿用原来的运行方式：

```bash
flutter pub get
flutter run -d chrome
```

## 后端

后端说明和启动方式见：

- [server/README.md](server/README.md)

核心特点：

- FastAPI + Uvicorn
- SQLite + SQLAlchemy async
- Chroma 向量库封装
- `/api/chat/stream` SSE 流式接口
- 日记 / 计划 / 记忆 / 心情接口骨架
