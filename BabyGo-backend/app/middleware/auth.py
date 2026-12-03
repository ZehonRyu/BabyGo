from fastapi import Request, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from app.utils.security import decode_access_token
from app.crud.user import get_user_by_id
from app.db.session import get_db
from app.services.assistant_policy import PARENT_ONLY_DETAIL, is_kid_role, session_role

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

        request.state.user_id = payload.get("user_id")
        request.state.role = session_role(payload.get("role"))
        request.state.child_id = payload.get("child_id")
        request.state.token = token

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

async def get_current_admin_user(request: Request):
    """仅管理员可访问"""
    user = await get_current_user(request)
    if is_kid_role(get_request_role(request)):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="需要管理员权限")
    if not user.is_admin:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="需要管理员权限")
    return user
