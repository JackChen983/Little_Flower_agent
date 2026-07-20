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

常用检查和打包命令：

```bash
flutter analyze
flutter build windows
flutter build apk
```

打包前建议先启动后端，再完整走一遍聊天、日记、计划、设置页。

## 后端

后端说明和启动方式见：

- [server/README.md](server/README.md)

核心特点：

- FastAPI + Uvicorn
- SQLite + SQLAlchemy async
- Chroma 向量库封装
- DeepSeek / OpenAI 兼容协议大模型调用
- `/api/chat/stream` SSE 流式接口
- 聊天会话与消息持久化接口
- 日记 / 计划 / 记忆 / 心情基础接口

## 本地联调顺序

1. 启动后端：

```bash
cd server
.venv\Scripts\activate
python -m uvicorn main:app --host 127.0.0.1 --port 8001 --reload
```

2. 启动前端：

```bash
flutter run -d chrome
```

3. 在 App 的“我的”页面确认 API 地址：

```text
http://127.0.0.1:8001
```
