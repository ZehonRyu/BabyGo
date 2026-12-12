from fastapi import Request, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from app.utils.security import decode_access_token
from app.crud.user import get_user_by_id
from app.crud.session import get_valid_session
from app.db.session import get_db, SessionLocal
from app.services.assistant_policy import PARENT_ONLY_DETAIL, is_kid_role, session_role

# 401 用结构化 detail，前端据此区分「被挤下线」和「普通未登录」
SESSION_REVOKED_DETAIL = {
    "code": "session_revoked",
    "message": "账号已在其他设备登录，当前设备已退出",
}


class JWTBearer(HTTPBearer):
    def __init__(self, auto_error: bool = True):
        super().__init__(auto_error=auto_error)

    async def __call__(self, request: Request):
        credentials: HTTPAuthorizationCredentials = await super().__call__(request)
        if not credentials:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="未提供认证令牌")

        token = credentials.credentials
        payload = decode_access_token(token)

        if not payload:
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="无效或过期的令牌")

        # 会话校验：令牌必须对应一条仍然有效的登录会话。
        # 同一账号在别处重新登录后，旧令牌会在这里被拒绝（排他登录）。
        sid = payload.get("sid")
        db = SessionLocal()
        try:
            session = get_valid_session(db, sid)
        finally:
            db.close()
        if not session:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail=SESSION_REVOKED_DETAIL,
            )

        request.state.user_id = payload.get("user_id")
        request.state.role = session_role(payload.get("role"))
        request.state.child_id = payload.get("child_id")
        request.state.token = token
        request.state.sid = sid

        return credentials

def get_request_role(request: Request) -> str:
    return session_role(getattr(request.state, "role", None))


def get_request_child_id(request: Request):
    value = getattr(request.state, "child_id", None)
    try:
        return int(value) if value is not None else None
    except (TypeError, ValueError):
        return None

async def get_current_user(request: Request):
    if not hasattr(request.state, "user_id"):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="未认证")

    db = next(get_db())
    user = get_user_by_id(db, request.state.user_id)

    if not user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="用户不存在")

    # 之前只按 id 查人、不校验状态，导致禁用账号在 access token 有效期内还能继续用
    if not getattr(user, "status", True):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="账号已禁用")

    return user

async def get_current_parent_user(request: Request):
    """获取当前登录的家庭账号（家长或处于儿童会话的同一账号均可）。

    家长专属写操作请改用 require_parent_session，不要信任客户端上报的 role。
    """
    user = await get_current_user(request)
    return user

async def require_parent_session(request: Request, detail: str = PARENT_ONLY_DETAIL):
    """仅允许家长/管理员会话。儿童会话令牌一律拒绝。"""
    user = await get_current_user(request)
    if is_kid_role(get_request_role(request)):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=detail)
    return user


GUARDIAN_ONLY_DETAIL = "该账号仅用于被监督，不能行使家长权限"


async def require_guardian(request: Request):
    """监督者专属操作：家长会话 + 账号本身不是「仅被监督账号」。

    孩子用自己手机号注册的独立账号，在被家庭关系绑定后会置 supervised_only。
    这类账号可以确认承诺、上报状态、申请兑换，但不能建儿童档案、不能监督别人、
    不能发时间币、不能审批兑换，避免「自己开个小号当家长」绕过监督。
    """
    user = await require_parent_session(request, detail=GUARDIAN_ONLY_DETAIL)
    if getattr(user, "supervised_only", False):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail=GUARDIAN_ONLY_DETAIL)
    return user

async def get_current_admin_user(request: Request):
    """仅管理员可访问"""
    user = await get_current_user(request)
    if is_kid_role(get_request_role(request)):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="需要管理员权限")
    if not user.is_admin:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="需要管理员权限")
    return user
