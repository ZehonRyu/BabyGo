from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from app.schemas.user import (
    ParentUserCreate, ParentUserLogin, TokenResponse, ParentUserResponse, RefreshTokenRequest,
    VerifyPasswordRequest, UserUpdateRequest, DeleteAccountRequest, EnterKidSessionRequest,
    SmsCodeRequest,
)
from app.crud.user import (
    create_user, authenticate_user, get_user_by_phone, update_last_login, update_user_info,
    get_user_by_id, delete_user,
)
from app.crud.sms import issue_code, verify_code
from app.crud.child import get_child_by_id
from app.utils.security import (
    create_access_token, create_refresh_token, decode_refresh_token, verify_password,
)
from app.db.session import get_db
from app.middleware.auth import (
    SESSION_REVOKED_DETAIL, get_current_parent_user, JWTBearer, require_parent_session,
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


def _issue_tokens(
    user,
    db: Session,
    role: Optional[str] = None,
    child_id: Optional[int] = None,
    reuse_sid: Optional[int] = None,
) -> dict:
    """签发双令牌。每个会话对应一条 user_session 记录，令牌里携带 sid。

    reuse_sid 用于刷新令牌：续期不新建会话，避免自己把自己挤掉。
    新登录不传 reuse_sid，会挤掉同维度的旧会话（排他登录）。
    """
    from app.crud.session import create_session, get_valid_session, touch_session

    payload = _build_token_payload(user, role=role, child_id=child_id)
    resolved_role = payload["role"]
    resolved_child = payload.get("child_id")

    session = get_valid_session(db, reuse_sid) if reuse_sid else None
    if session:
        touch_session(db, session)
        sid = session.id
    else:
        session = create_session(
            db,
            user.id,
            role=resolved_role,
            child_id=resolved_child,
        )
        sid = session.id

    payload["sid"] = sid
    access = create_access_token(data=payload)
    refresh_data = {
        "user_id": user.id,
        "phone": user.phone,
        "role": payload["role"],
        "sid": sid,
    }
    if resolved_child is not None:
        refresh_data["child_id"] = resolved_child
    refresh = create_refresh_token(data=refresh_data)
    return {
        "access_token": access,
        "refresh_token": refresh,
        "token_type": "bearer",
        "expires_in": settings.JWT_ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        "session_role": payload["role"],
        "session_child_id": resolved_child,
        "user": user,
    }


@router.post("/sms-code", response_model=dict)
def send_sms_code(body: SmsCodeRequest, db: Session = Depends(get_db)):
    """获取短信验证码。

    尚未接入真实短信通道时（SMS_DEV_MODE），默认码为 123456，同时把码回传给
    客户端便于联调；接入服务商后只需关闭开发模式，响应里的 dev_code 会消失。
    """
    try:
        code, ttl = issue_code(db, body.phone, body.purpose)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
    payload = {
        "ok": True,
        "expires_in": ttl,
        "interval": settings.SMS_SEND_INTERVAL_SECONDS,
    }
    if settings.SMS_DEV_MODE:
        payload["dev_code"] = code
    return payload


@router.post("/register", response_model=TokenResponse)
def register(user: ParentUserCreate, db: Session = Depends(get_db)):
    db_user = get_user_by_phone(db, user.phone)
    if db_user:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="手机号已注册")

    try:
        verify_code(db, user.phone, "register", user.code)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))

    new_user = create_user(db, user)
    update_last_login(db, new_user.id)
    return _issue_tokens(new_user, db)


@router.post("/login", response_model=TokenResponse)
def login(user: ParentUserLogin, db: Session = Depends(get_db)):
    db_user = authenticate_user(db, user.phone, user.password)
    if not db_user:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="手机号或密码错误")
    if not getattr(db_user, "status", True):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="账号已禁用")

    # 验证码在密码校验之后、签发令牌之前，避免用验证码探测账号是否存在
    try:
        verify_code(db, user.phone, "login", user.code)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))

    update_last_login(db, db_user.id)
    # 仅被监督账号（孩子用自己的手机号注册并被家长绑定）：登录即孩子身份，
    # 不签发家长会话，从源头上避免孩子账号反过来行使家长权限。
    if getattr(db_user, "supervised_only", False):
        return _issue_tokens(db_user, db, role="kid")
    # 排他登录：本次登录会让该账号此前登录的家长会话全部失效
    return _issue_tokens(db_user, db)


@router.post("/refresh", response_model=TokenResponse)
def refresh_token(body: RefreshTokenRequest, db: Session = Depends(get_db)):
    payload = decode_refresh_token(body.refresh_token)
    if not payload:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="刷新令牌无效或已过期")
    user_id = payload.get("user_id")
    user = get_user_by_id(db, user_id)
    if not user or not getattr(user, "status", True):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="用户不存在或已禁用")

    from app.crud.session import get_valid_session

    sid = payload.get("sid")
    session = get_valid_session(db, sid)
    if not session:
        # 会话已被挤下线：不允许靠刷新令牌复活
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=SESSION_REVOKED_DETAIL,
        )

    role = session_role(payload.get("role"))
    child_id = payload.get("child_id") if role == "kid" else None
    if role != "kid":
        role = "admin" if user.is_admin else "parent"
    if session.session_role != role or (role == "kid" and session.child_id != child_id):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=SESSION_REVOKED_DETAIL,
        )
    return _issue_tokens(user, db, role=role, child_id=child_id, reuse_sid=session.id)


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
    if not child:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    # 建档家长，或该孩子的共同监督者（另一位家长）都可以在这台手机上进入儿童模式
    if child.parent_id != current_user.id:
        from app.crud.bond import is_child_guardian

        if not is_child_guardian(db, child.id, current_user.id):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    # 儿童会话按 child 独立排他：不会影响家长自己手机上的登录，
    # 但同一个孩子在第二台手机上进入时，会挤掉前一台（每个孩子只能有一台手机）。
    return _issue_tokens(current_user, db, role="kid", child_id=child.id)


@router.post("/exit-kid-session", response_model=TokenResponse, dependencies=[Depends(jwt_bearer)])
def exit_kid_session(
    body: VerifyPasswordRequest,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """离开儿童会话：校验家长密码后签发家长/管理员令牌，并注销当前儿童会话。"""
    if getattr(current_user, "supervised_only", False):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="该账号仅用于被监督，没有家长端",
        )
    if not verify_password(body.password, current_user.password_hash):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="密码不正确")
    from app.crud.session import revoke_session

    revoke_session(db, getattr(request.state, "sid", None), reason="logout")
    return _issue_tokens(current_user, db)


class DeviceActivateRequest(BaseModel):
    code: str = Field(..., min_length=6, max_length=6)
    device_id: Optional[str] = Field(default=None, max_length=80)


@router.post("/activate-device", response_model=TokenResponse)
def activate_device(
    body: DeviceActivateRequest,
    db: Session = Depends(get_db),
):
    """孩子那台手机用 6 位设备码激活，直接进入小孩视图。

    不需要孩子注册，也不需要家长交出密码——孩子手机上登录的是家长账号的一个
    受限会话（role=kid + child_id），按 child 维度排他，不会把家长那台手机踢下线。
    """
    from app.crud.bond import redeem_device_code

    try:
        bond, child_id = redeem_device_code(db, body.code, body.device_id)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
    guardian = get_user_by_id(db, bond.created_by or bond.owner_id)
    if not guardian:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="关系已失效")
    update_last_login(db, guardian.id)
    return _issue_tokens(guardian, db, role="kid", child_id=child_id)


@router.post("/logout", dependencies=[Depends(jwt_bearer)])
def logout(
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """主动登出：注销当前会话，其余设备的会话不受影响。"""
    from app.crud.session import revoke_session

    revoke_session(db, getattr(request.state, "sid", None), reason="logout")
    return {"ok": True}


@router.post("/lookup", dependencies=[Depends(jwt_bearer)])
def lookup_by_phone(body: dict, db: Session = Depends(get_db)):
    """按手机号查找可绑定的用户。只返回 id 和脱敏昵称，不暴露其它信息。"""
    phone = str(body.get("phone") or "").strip()
    if len(phone) != 11:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="手机号格式错误")
    user = get_user_by_phone(db, phone)
    if not user or not getattr(user, "status", True):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="未找到该用户")
    return {"id": user.id, "nickname": user.nickname}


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
