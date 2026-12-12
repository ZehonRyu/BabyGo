"""登录会话的读写：排他登录的核心逻辑。

排他维度：
- 家长/管理员：同一 user_id 同时只允许一个有效会话。
- 儿童会话：同一 child_id 同时只允许一个有效会话（跨账号也互斥）。
- 独立孩子账号（只有 kid 会话、没有 child_id）：按 user_id 排他。

这样家长手机与孩子设备可以同时在线；同一账号在两台设备上以家长身份重复登录、
或同一个孩子在第二台手机上进入儿童模式时，后登录的会把先登录的挤下线。
"""

from datetime import datetime
from typing import Optional

from sqlalchemy.orm import Session

from app.models.session import UserSession

PARENT_ROLES = ("parent", "admin")
CHILD_SESSION_ROLE = "kid"


def _same_scope_query(db: Session, user_id: int, role: str, child_id: Optional[int]):
    """定位与本次登录处于同一排他维度的既有会话。"""
    query = db.query(UserSession).filter(
        UserSession.user_id == user_id,
        UserSession.revoked == False,  # noqa: E712
        UserSession.session_role == role,
    )
    if role == CHILD_SESSION_ROLE and child_id is not None:
        query = query.filter(UserSession.child_id == child_id)
    return query


def create_session(
    db: Session,
    user_id: int,
    role: str = "parent",
    child_id: Optional[int] = None,
    platform: Optional[str] = None,
) -> UserSession:
    """创建会话并挤掉同维度旧会话，返回新会话（sid 即其 id）。"""
    role = role if role in (*PARENT_ROLES, CHILD_SESSION_ROLE) else "parent"
    now = datetime.utcnow()

    # 同一账号同维度互踢
    _same_scope_query(db, user_id, role, child_id).update(
        {
            UserSession.revoked: True,
            UserSession.revoked_reason: "replaced",
            UserSession.revoked_at: now,
        },
        synchronize_session=False,
    )

    # 同一个孩子只能有一台手机在儿童模式：跨账号也互斥
    # （爸爸/妈妈各自的手机进入同一个孩子的儿童模式，后进入的挤掉前一个）
    if role == CHILD_SESSION_ROLE and child_id is not None:
        db.query(UserSession).filter(
            UserSession.session_role == CHILD_SESSION_ROLE,
            UserSession.child_id == child_id,
            UserSession.revoked == False,  # noqa: E712
        ).update(
            {
                UserSession.revoked: True,
                UserSession.revoked_reason: "replaced",
                UserSession.revoked_at: now,
            },
            synchronize_session=False,
        )

    session = UserSession(
        user_id=user_id,
        session_role=role,
        child_id=child_id if role == CHILD_SESSION_ROLE else None,
        platform=platform,
        last_seen_at=now,
    )
    db.add(session)
    db.commit()
    db.refresh(session)
    return session


def get_valid_session(db: Session, sid) -> Optional[UserSession]:
    """返回仍然有效的会话；不存在、已注销、已过期都返回 None。"""
    try:
        sid_int = int(sid)
    except (TypeError, ValueError):
        return None
    session = db.query(UserSession).filter(UserSession.id == sid_int).first()
    if not session or session.revoked:
        return None
    return session


def touch_session(db: Session, session: UserSession):
    """更新最近活跃时间，不抛异常（不影响主流程）。"""
    try:
        session.last_seen_at = datetime.utcnow()
        db.commit()
    except Exception:
        db.rollback()


def revoke_session(db: Session, sid, reason: str = "logout") -> bool:
    try:
        sid_int = int(sid)
    except (TypeError, ValueError):
        return False
    session = db.query(UserSession).filter(UserSession.id == sid_int).first()
    if not session or session.revoked:
        return False
    session.revoked = True
    session.revoked_reason = reason
    session.revoked_at = datetime.utcnow()
    db.commit()
    return True


def revoke_all_sessions(db: Session, user_id: int, reason: str = "password_changed") -> int:
    """把某账号的全部会话置为失效（改密码、注销账号时用）。"""
    now = datetime.utcnow()
    count = db.query(UserSession).filter(
        UserSession.user_id == user_id,
        UserSession.revoked == False,  # noqa: E712
    ).update(
        {
            UserSession.revoked: True,
            UserSession.revoked_reason: reason,
            UserSession.revoked_at: now,
        },
        synchronize_session=False,
    )
    db.commit()
    return count


def active_session_count(db: Session, user_id: int) -> int:
    return db.query(UserSession).filter(
        UserSession.user_id == user_id,
        UserSession.revoked == False,  # noqa: E712
    ).count()
