from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.schemas.user import (
    ParentUserCreate, ParentUserLogin, TokenResponse, ParentUserResponse, RefreshTokenRequest,
    VerifyPasswordRequest,
)
from app.crud.user import create_user, authenticate_user, get_user_by_phone, update_last_login, update_user_info, get_user_by_id
from app.utils.security import (
    create_access_token, create_refresh_token, decode_refresh_token, verify_password,
)
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, JWTBearer
from app.core.config import settings

router = APIRouter(prefix="/api/user", tags=["user"])
jwt_bearer = JWTBearer()


def _build_token_payload(user) -> dict:
    return {
        "user_id": user.id,
        "phone": user.phone,
        "role": "admin" if user.is_admin else "parent",
    }


def _issue_tokens(user) -> dict:
    payload = _build_token_payload(user)
    access = create_access_token(data=payload)
    refresh = create_refresh_token(data={"user_id": user.id, "phone": user.phone})
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "bearer",
        "expires_in": settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60,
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
    return _issue_tokens(user)


@router.post("/verify-password", dependencies=[Depends(jwt_bearer)])
def verify_parent_password(
    body: VerifyPasswordRequest,
    current_user=Depends(get_current_parent_user),
):
    """儿童端退出 / 敏感操作门禁：校验当前登录家长密码。"""
    if not verify_password(body.password, current_user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="密码不正确")
    return {"ok": True}


@router.get("/me", response_model=ParentUserResponse, dependencies=[Depends(jwt_bearer)])
def get_me(current_user=Depends(get_current_parent_user)):
    return current_user


@router.put("/me", response_model=ParentUserResponse, dependencies=[Depends(jwt_bearer)])
def update_me(
    nickname: str = None,
    avatar_url: str = None,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    return update_user_info(db, current_user.id, nickname, avatar_url)
