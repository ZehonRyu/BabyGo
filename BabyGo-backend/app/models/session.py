"""登录会话表：实现账号排他登录（同一账号的家长身份同时只允许一处在线）。

设计要点：
- 家长/管理员会话按 user_id 排他：新登录会让旧的家长会话失效。
- 儿童会话按 (user_id, child_id) 排他：家长手机与孩子设备可以各自在线，互不踢。
- 中间件每次请求校验会话是否仍然有效，被挤下线的设备会收到 401。
"""

from sqlalchemy import (
    Column, Integer, String, DateTime, Boolean, ForeignKey, func,
)
from app.db.session import Base


class UserSession(Base):
    __tablename__ = "user_session"

    id = Column(Integer, primary_key=True, autoincrement=True)
    user_id = Column(
        Integer, ForeignKey("parent_user.id"), nullable=False, index=True,
        comment="所属账号",
    )
    session_role = Column(
        String(20), nullable=False, default="parent",
        comment="parent/admin/kid",
    )
    child_id = Column(
        Integer, nullable=True,
        comment="儿童会话对应的孩子档案 id；家长会话为空",
    )
    platform = Column(String(20), nullable=True, comment="android/ios/web/unknown")
    created_at = Column(DateTime, server_default=func.now())
    last_seen_at = Column(DateTime, server_default=func.now())
    revoked = Column(Boolean, nullable=False, default=False, index=True)
    revoked_reason = Column(
        String(50), nullable=True,
        comment="replaced=被新登录挤下线 logout=主动登出 password_changed=改密码",
    )
    revoked_at = Column(DateTime, nullable=True)
