from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from app.schemas.user import (
    ParentUserCreate, ParentUserLogin, TokenResponse, ParentUserResponse, RefreshTokenRequest,
    VerifyPasswordRequest, UserUpdateRequest, DeleteAccountRequest, EnterKidSessionRequest,
)
from app.crud.user import (
    create_user, authenticate_user, get_user_by_phone, update_last_login, update_user_info,
    get_user_by_id, delete_user,
)
from app.crud.child import get_child_by_id
from app.utils.security import (
    create_access_token, create_refresh_token, decode_refresh_token, verify_password,
)
from app.db.session import get_db
from app.middleware.auth import (
    get_current_parent_user, JWTBearer, require_parent_session,
)
from app.core.config import settings
from app.services.assistant_policy import session_role

router = APIRouter(prefix="/api/user", tags=["user"])
jwt_bearer = JWTBearer()


def _build_token_payload(user, role: Optional[str] = None, child_id: Optional[int] = None) -> dict:
    resolved = session_role(role) if role else ("admin" if user.is_admin else "parent")
    if resolved == "kid":
        payload = {"user_id": user.id, "phone": user.phone, "role": "kid"}
        if child_id is not None:
            payload["child_id"] = int(child_id)
        return payload
    return {
        "user_id": user.id,
        "phone": user.phone,
        "role": "admin" if user.is_admin else "parent",
    }


def _issue_tokens(user, role: Optional[str] = None, child_id: Optional[int] = None) -> dict:
    payload = _build_token_payload(user, role=role, child_id=child_id)
    access = create_access_token(data=payload)
    refresh_data = {
        "user_id": user.id,
        "phone": user.phone,
        "role": payload["role"],
    }
    if payload.get("child_id") is not None:
        refresh_data["child_id"] = payload["child_id"]
    refresh = create_refresh_token(data=refresh_data)
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "bearer",
        "expires_in": settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        "session_role": payload["role"],
        "session_child_id": payload.get("child_id"),
        "user": user,
    }


@router.post("/register", response_model=TokenResponse)
def register(user: ParentUserCreate, db: Session = Depends(get_db)):
    db_user = get_user_by_phone(db, user.phone)
    if db_user:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="手机号已注册")

    new_user = create_user(db, user)
    update_last_login(db, new_user.id)
    return _issue_tokens(new_user)


@router.post("/login", response_model=TokenResponse)
def login(user: ParentUserLogin, db: Session = Depends(get_db)):
    db_user = authenticate_user(db, user.phone, user.password)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="手机号或密码错误")
    if not getattr(db_user, "status", True):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="账号已禁用")

    update_last_login(db, db_user.id)
    return _issue_tokens(db_user)


@router.post("/refresh", response_model=TokenResponse)
def refresh_token(body: RefreshTokenRequest, db: Session = Depends(get_db)):
    payload = decode_refresh_token(body.refresh_token)
    if not payload:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="刷新令牌无效或已过期")
    user_id = payload.get("user_id")
    user = get_user_by_id(db, user_id)
    if not user or not getattr(user, "status", True):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="用户不存在或已禁用")
    role = session_role(payload.get("role"))
    child_id = payload.get("child_id") if role == "kid" else None
    if role != "kid":
        role = "admin" if user.is_admin else "parent"
    return _issue_tokens(user, role=role, child_id=child_id)


@router.post("/verify-password", dependencies=[Depends(jwt_bearer)])
def verify_parent_password(
    body: VerifyPasswordRequest,
    current_user=Depends(get_current_parent_user),
):
    """儿童端退出 / 敏感操作门禁：校验当前登录家长密码。"""
    if not verify_password(body.password, current_user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="密码不正确")
    return {"ok": True}


@router.post("/enter-kid-session", response_model=TokenResponse, dependencies=[Depends(jwt_bearer)])
def enter_kid_session(
    body: EnterKidSessionRequest,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """进入儿童会话：签发 role=kid 的令牌。以服务端会话为准，不再信任客户端上报的 role。"""
    child = get_child_by_id(db, body.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return _issue_tokens(current_user, role="kid", child_id=child.id)


@router.post("/exit-kid-session", response_model=TokenResponse, dependencies=[Depends(jwt_bearer)])
def exit_kid_session(
    body: VerifyPasswordRequest,
    current_user=Depends(get_current_parent_user),
):
    """离开儿童会话：校验家长密码后签发家长/管理员令牌。"""
    if not verify_password(body.password, current_user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="密码不正确")
    return _issue_tokens(current_user)


@router.get("/me", response_model=ParentUserResponse, dependencies=[Depends(jwt_bearer)])
def get_me(current_user=Depends(get_current_parent_user)):
    return current_user


@router.put("/me", response_model=ParentUserResponse, dependencies=[Depends(jwt_bearer)])
def update_me(
    body: UserUpdateRequest,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    next_nickname = body.nickname.strip() if body.nickname is not None else None
    if next_nickname is not None and not next_nickname:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="昵称不能为空")
    next_avatar = body.avatar_url.strip() if body.avatar_url is not None else None
    if body.avatar_url is not None:
        next_avatar = next_avatar or None
    return update_user_info(db, current_user.id, next_nickname, next_avatar)


@router.post("/me/delete", dependencies=[Depends(jwt_bearer)])
def delete_me(
    body: DeleteAccountRequest,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    """注销账号并删除名下家庭数据。需家长会话 + 密码确认。"""
    if not verify_password(body.password, current_user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="密码不正确")
    delete_user(db, current_user.id)
    return {"ok": True, "deleted": True}
