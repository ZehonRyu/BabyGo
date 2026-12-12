from fastapi import FastAPI, Request, HTTPException, Depends
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from fastapi.staticfiles import StaticFiles
from fastapi.security import HTTPBearer
from app.api import user, child, task, tomato, reward, promise, admin, habit, family, app_release, assistant, upload, bond, push, coach, coach_diy, goal, assistant_chat, evidence
from app.db.session import engine, Base, SessionLocal
from app.core.config import settings
from app.middleware.auth import JWTBearer
# 导入所有模型，确保表被创建
from app.models import user as _user_model
from app.models import child as _child_model
from app.models import task as _task_model
from app.models import reward as _reward_model
from app.models import promise as _promise_model
from app.models import tomato as _tomato_model
from app.models import check_config as _check_config_model
from app.models import habit as _habit_model
from app.models import sms_code as _sms_code_model
from app.models import assistant_memory as _assistant_memory_model
from app.models import bond as _bond_model
from app.models.bond import DeviceToken as _device_token_model
from app.models import goal as _goal_model
from app.db.migrate import ensure_runtime_schema
from app.services.lan_discovery import start_lan_discovery
from app.services.device_monitor import start_monitor

start_lan_discovery()
start_monitor()

Base.metadata.create_all(bind=engine)
ensure_runtime_schema(engine)

app = FastAPI(title="小成长星·儿童成长激励打卡App", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def maintenance_gate(request: Request, call_next):
    """维护模式：拦截业务 API（登录/健康检查/管理员配置放行）"""
    path = request.url.path
    if request.method == "OPTIONS":
        return await call_next(request)
    if path in ("/", "/health", "/api/user/login", "/api/user/register", "/api/user/sms-code", "/api/user/refresh", "/api/app/version", "/api/app/download", "/ws/bond"):
        return await call_next(request)
    if path.startswith("/uploads"):
        return await call_next(request)
    if path.startswith("/docs") or path.startswith("/openapi") or path.startswith("/redoc"):
        return await call_next(request)
    # 管理员配置与登录相关：/api/user/me 仍走业务鉴权，但维护模式不拦登录刷新
    if path.startswith("/api/admin"):
        return await call_next(request)
    if path in ("/api/user/login", "/api/user/register", "/api/user/sms-code", "/api/user/refresh"):
        return await call_next(request)

    db = SessionLocal()
    try:
        from app.crud.habit import get_system_value
        mode = (get_system_value(db, "maintenance_mode", "false") or "false").lower()
        if mode in ("true", "1", "yes", "on"):
            msg = get_system_value(db, "maintenance_message", "系统维护中，请稍后再试")
            return JSONResponse(status_code=503, content={"detail": msg})
    except Exception:
        pass
    finally:
        db.close()
    return await call_next(request)


jwt_bearer = JWTBearer()

app.include_router(user.router)
app.include_router(app_release.router)
app.include_router(child.router, dependencies=[Depends(jwt_bearer)])
app.include_router(task.router, dependencies=[Depends(jwt_bearer)])
app.include_router(tomato.router, dependencies=[Depends(jwt_bearer)])
app.include_router(reward.router, dependencies=[Depends(jwt_bearer)])
app.include_router(promise.router, dependencies=[Depends(jwt_bearer)])
app.include_router(admin.router, dependencies=[Depends(jwt_bearer)])
app.include_router(habit.router, dependencies=[Depends(jwt_bearer)])
app.include_router(habit.admin_router, dependencies=[Depends(jwt_bearer)])
app.include_router(family.router, dependencies=[Depends(jwt_bearer)])
app.include_router(assistant.router, dependencies=[Depends(jwt_bearer)])
app.include_router(upload.router, dependencies=[Depends(jwt_bearer)])
app.include_router(bond.router, dependencies=[Depends(jwt_bearer)])
app.include_router(coach.router, dependencies=[Depends(jwt_bearer)])
app.include_router(coach_diy.router, dependencies=[Depends(jwt_bearer)])
app.include_router(goal.router, dependencies=[Depends(jwt_bearer)])
app.include_router(evidence.router, dependencies=[Depends(jwt_bearer)])
app.include_router(assistant_chat.router, dependencies=[Depends(jwt_bearer)])
# WebSocket 自己校验 query 里的 token，不能套 HTTPBearer。
app.include_router(push.router)

# 本地打卡/头像预览目录（非生产对象存储）
from app.api.upload import UPLOAD_DIR
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
app.mount("/uploads", StaticFiles(directory=str(UPLOAD_DIR)), name="uploads")

@app.get("/")
def read_root():
    return {"message": "小成长星·儿童成长激励打卡App API服务"}

@app.get("/health")
def health_check():
    return {"status": "healthy"}

if __name__ == "__main__":
    import uvicorn
    uvicorn.run(app, host="0.0.0.0", port=8000)
