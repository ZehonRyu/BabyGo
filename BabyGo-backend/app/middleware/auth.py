from fastapi import Request, HTTPException, status
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from app.utils.security import decode_access_token
from app.crud.user import get_user_by_id
from app.db.session import get_db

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
        request.state.role = payload.get("role", "parent")
        request.state.token = token

        return credentials

async def get_current_user(request: Request):
    if not hasattr(request.state, "user_id"):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="未认证")

    db = next(get_db())
    user = get_user_by_id(db, request.state.user_id)

    if not user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="用户不存在")

    return user

async def get_current_parent_user(request: Request):
    """获取当前用户（家长或管理员均可访问家长端 API）"""
    user = await get_current_user(request)
    return user

async def get_current_admin_user(request: Request):
    """仅管理员可访问"""
    user = await get_current_user(request)
    if not user.is_admin:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="需要管理员权限")
    return user
