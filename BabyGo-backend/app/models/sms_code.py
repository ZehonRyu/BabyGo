"""短信验证码记录：注册/登录共用的短期凭证。

设计要点：
- 只存哈希，明文仅出现在发送接口的返回值（开发模式）与短信内容里。
- 一个手机号 + 用途同一时刻只保留最新一条有效码，重新获取会让旧码失效。
- 有效期、发送间隔、尝试次数都由记录本身表达，多进程部署同样成立。
"""

from sqlalchemy import Column, Integer, String, DateTime, Boolean, func
from app.db.session import Base


class SmsCode(Base):
    __tablename__ = "sms_code"

    id = Column(Integer, primary_key=True, autoincrement=True)
    phone = Column(String(20), nullable=False, index=True)
    purpose = Column(
        String(20), nullable=False, default="login",
        comment="login/register/reset",
    )
    code_hash = Column(String(64), nullable=False, comment="验证码哈希，明文不落库")
    attempts = Column(Integer, nullable=False, default=0, comment="已尝试次数")
    used = Column(Boolean, nullable=False, default=False, index=True)
    expires_at = Column(DateTime, nullable=False)
    created_at = Column(DateTime, server_default=func.now(), index=True)
