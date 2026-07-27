# 智能陪伴后端骨架

这是按照《智能陪伴 App 后端开发文档》先落下来的第一版 FastAPI 后端框架，重点是把目录、接口边界、鉴权、数据库、SSE 流式聊天主链路先搭稳。

## 当前已具备

- `FastAPI + Uvicorn` 服务入口
- `/docs` 自动接口文档
- `Authorization: Bearer <token>` 简单鉴权
- `SQLite + SQLAlchemy async` 业务数据落库
- `Alembic` 数据库迁移骨架
- `Chroma` 向量库封装与无依赖回退
- `/api/chat/stream` SSE 流式接口
- `/api/diary/*`、`/api/plan/*`、`/api/mood/*`、`/api/memory/*` 基础路由
- `scheduler` 定时任务骨架
- OpenAI 兼容协议 LLM 封装，未配真实 key 时自动走本地 mock

## 目录

```text
server/
├── main.py
├── core/
├── api/
├── services/
├── models/
├── schemas/
├── db/
└── data/
```

## 启动

```bash
cd server
python -m venv .venv
.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
python -m uvicorn main:app --host 0.0.0.0 --port 8001
```

首次安装依赖后，如果你想手动执行正式迁移，也可以运行：

```bash
.venv\Scripts\python.exe -m alembic upgrade head
```

打开：

- Swagger: `http://192.168.1.19:8001/docs`
- 健康检查: `http://192.168.1.19:8001/healthz`

如果你在 Windows + PowerShell 下使用 `--reload` 时看到“启动完成后立刻退出”，先用上面的非热重载命令确认服务是否能稳定运行。确认没问题后，再尝试：

```bash
python -m uvicorn main:app --reload --host 0.0.0.0 --port 8001 --log-level debug
```

如果前端 APK 要装到手机真机上，请让手机和电脑连同一个 Wi-Fi，并把 App 里的接口地址改成电脑的局域网 IP，例如 `http://192.168.1.19:8001`。`localhost` 和 `127.0.0.1` 只会指向当前设备自己。

## 数据库说明

- 主业务数据默认落到 `server/data/companion.db`
- 长期记忆向量索引默认落到 `server/data/chroma`
- 服务启动时会自动建表，并兼容补齐旧版本缺失字段
- 现在已经提供 `Alembic` 迁移目录，后续新增字段可以通过迁移文件演进，不需要继续把所有变更都写死在启动逻辑里

## 鉴权

所有 `/api/*` 路由默认需要 Bearer Token：

```text
Authorization: Bearer companion-dev-token
```

可以在 `.env` 里改成你自己的串。

## 目前的实现策略

- 聊天流式接口已经能通，即使没配真实大模型 key，也会走本地 mock 回复，方便先联调 App。
- 意图分类、日记整理、计划拆解、记忆检索已经有服务层位置和基本返回结构，但提示词和效果优化还在后续迭代范围。
- `W1` 目标基本对齐文档：骨架、LLM 封装、`/chat/stream` 直通先完成。

## 后续建议顺序

1. 先本地跑起服务并用 `/docs` 过一遍接口
2. 前端先把聊天接口切到真实 `/api/chat/stream`
3. 再补消息会话、日记生成、计划状态流转的端到端联调
4. 最后把长期记忆提炼与画像更新做深
