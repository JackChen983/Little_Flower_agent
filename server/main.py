from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.openapi.docs import get_swagger_ui_html
from fastapi.responses import HTMLResponse

from api.router import api_router
from core.config import get_settings
from core.scheduler import build_scheduler, shutdown_scheduler, startup_scheduler
from db.database import init_db


@asynccontextmanager
async def lifespan(app: FastAPI):
    """应用生命周期：启动时建表和启动定时任务，关闭时优雅释放资源。"""
    settings = get_settings()
    await init_db()
    scheduler = build_scheduler()
    await startup_scheduler(scheduler)
    app.state.scheduler = scheduler
    app.state.settings = settings
    yield
    await shutdown_scheduler(scheduler)


settings = get_settings()
openapi_tags = [
    {"name": "聊天", "description": "聊天流式回复与对话陪伴能力。"},
    {"name": "日记", "description": "日记生成、重写和月度列表查询。"},
    {"name": "计划", "description": "计划解析、列表读取和状态更新。"},
    {"name": "情绪", "description": "情绪统计与趋势数据查询。"},
    {"name": "记忆", "description": "长期记忆的查看与删除。"},
    {"name": "系统", "description": "服务健康检查等系统级接口。"},
]
app = FastAPI(
    title=settings.app_name,
    version="0.1.0",
    description="智能陪伴 App 后端服务接口文档",
    lifespan=lifespan,
    openapi_tags=openapi_tags,
    docs_url=None,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins,
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

app.include_router(api_router, prefix="/api")


def _build_docs_html() -> str:
    """生成增强版 Swagger 页面，在默认英文标签旁追加中文解释。"""
    swagger = get_swagger_ui_html(
        openapi_url=app.openapi_url,
        title="{} - 接口文档".format(settings.app_name),
        swagger_favicon_url="https://fastapi.tiangolo.com/img/favicon.png",
    )
    html = swagger.body.decode("utf-8")
    docs_script = """
<style>
  .zh-note {
    color: #6b7280;
    font-size: 12px;
    margin-left: 6px;
    font-weight: 400;
  }
  .swagger-zh-tip {
    margin: 12px 0 20px;
    padding: 12px 14px;
    border-radius: 10px;
    background: #f5f8ff;
    color: #334155;
    line-height: 1.6;
    border: 1px solid #dbe7ff;
  }
</style>
<script>
  (function () {
    const translations = {
      "Responses": "响应说明",
      "Response body": "响应体",
      "Request body": "请求体",
      "Parameters": "请求参数",
      "Code": "状态码",
      "Description": "说明",
      "Links": "链接",
      "Media type": "媒体类型",
      "Example Value": "示例值",
      "Schema": "数据结构",
      "No links": "暂无链接",
      "Authorize": "鉴权",
      "Available authorizations": "可用鉴权方式"
    };

    function appendZhNote(node, text) {
      if (!node || node.dataset.zhEnhanced === "true") {
        return;
      }
      const note = document.createElement("span");
      note.className = "zh-note";
      note.textContent = "（" + text + "）";
      node.appendChild(note);
      node.dataset.zhEnhanced = "true";
    }

    function enhanceText() {
      const nodes = document.querySelectorAll("h1,h2,h3,h4,h5,th,td,span,label,button,p");
      nodes.forEach((node) => {
        const text = (node.childNodes.length === 1 && node.childNodes[0].nodeType === Node.TEXT_NODE)
          ? node.textContent.trim()
          : "";
        if (!text || !translations[text]) {
          return;
        }
        appendZhNote(node, translations[text]);
      });
    }

    function injectTopTip() {
      const info = document.querySelector(".information-container .main");
      if (!info || document.querySelector(".swagger-zh-tip")) {
        return;
      }
      const tip = document.createElement("div");
      tip.className = "swagger-zh-tip";
      tip.innerHTML = "<strong>文档说明：</strong> 页面保留 Swagger 默认英文术语，并在旁边补充中文解释，便于对照理解。";
      info.appendChild(tip);
    }

    function runEnhance() {
      injectTopTip();
      enhanceText();
    }

    window.addEventListener("load", function () {
      runEnhance();
      const observer = new MutationObserver(runEnhance);
      observer.observe(document.body, { childList: true, subtree: true });
    });
  })();
</script>
"""
    return html.replace("</body>", docs_script + "\n</body>")


@app.get("/docs", include_in_schema=False)
async def custom_swagger_docs() -> HTMLResponse:
    """返回带中文术语注释的 Swagger 页面。"""
    return HTMLResponse(_build_docs_html())


@app.get(
    "/healthz",
    tags=["系统"],
    summary="健康检查",
    description="查看服务、数据库配置和当前向量提供方是否正常加载。",
)
async def healthz():
    return {
        "status": "ok",
        "app": settings.app_name,
        "database_url": settings.database_url,
        "embedding_provider": settings.embedding_provider,
    }
