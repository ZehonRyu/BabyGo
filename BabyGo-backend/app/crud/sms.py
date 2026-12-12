"""短信验证码的签发与校验。

尚未接入真实短信通道：SMS_DEV_MODE=True 时固定放行 SMS_DEV_CODE（默认 123456），
发送接口会把码回传给客户端，方便联调；接入真实通道只需把 SMS_DEV_MODE 关掉，
并在 ``_deliver`` 里补上服务商调用。
"""

import hashlib
import logging
import secrets
from datetime import datetime, timedelta

from sqlalchemy.orm import Session

from app.core.config import settings
from app.models.sms_code import SmsCode

logger = logging.getLogger(__name__)

PURPOSES = ("login", "register", "reset")


def _hash_code(phone: str, code: str) -> str:
    raw = f"{phone}:{code}:{settings.JWT_SECRET_KEY[:16]}"
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()


def _deliver(phone: str, code: str):
    """真实短信通道占位：接入服务商后在这里发送。"""
    if settings.SMS_DEV_MODE:
        logger.info("[SMS-DEV] %s 的验证码：%s", phone, code)
    else:
        logger.warning("[SMS] 未配置短信服务商，%s 的验证码未真正下发", phone)


def issue_code(db: Session, phone: str, purpose: str = "login"):
    """签发验证码，返回 (明文码, 有效期秒数)。失败抛 ValueError。"""
    if purpose not in PURPOSES:
        raise ValueError("验证码用途无效")
    now = datetime.now()
    interval = timedelta(seconds=settings.SMS_SEND_INTERVAL_SECONDS)

    recent = (
        db.query(SmsCode)
        .filter(
            SmsCode.phone == phone,
            SmsCode.purpose == purpose,
            SmsCode.created_at >= now - interval,
        )
        .first()
    )
    if recent:
        raise ValueError(
            f"验证码发送过于频繁，请 {settings.SMS_SEND_INTERVAL_SECONDS} 秒后再试"
        )

    day_start = now.replace(hour=0, minute=0, second=0, microsecond=0)
    today_count = (
        db.query(SmsCode)
        .filter(SmsCode.phone == phone, SmsCode.created_at >= day_start)
        .count()
    )
    if today_count >= settings.SMS_DAILY_LIMIT:
        raise ValueError("今日验证码发送次数已达上限，请明天再试")

    if settings.SMS_DEV_MODE:
        code = settings.SMS_DEV_CODE
    else:
        code = f"{secrets.randbelow(1_000_000):06d}"

    # 同一手机号 + 用途只保留最新一条有效码
    db.query(SmsCode).filter(
        SmsCode.phone == phone,
        SmsCode.purpose == purpose,
        SmsCode.used == False,  # noqa: E712
    ).update({SmsCode.used: True}, synchronize_session=False)

    db.add(
        SmsCode(
            phone=phone,
            purpose=purpose,
            code_hash=_hash_code(phone, code),
            expires_at=now + timedelta(seconds=settings.SMS_CODE_TTL_SECONDS),
        )
    )
    db.commit()
    _deliver(phone, code)
    return code, settings.SMS_CODE_TTL_SECONDS


def verify_code(db: Session, phone: str, purpose: str, code: str) -> bool:
    """校验验证码，失败抛 ValueError（消息可直接展示给用户）。"""
    code = (code or "").strip()
    if not code:
        raise ValueError("请输入短信验证码")
    if purpose not in PURPOSES:
        raise ValueError("验证码用途无效")

    # 开发模式：默认码万能放行，同时把待用记录标记为已用，避免残留
    if settings.SMS_DEV_MODE and code == settings.SMS_DEV_CODE:
        db.query(SmsCode).filter(
            SmsCode.phone == phone,
            SmsCode.purpose == purpose,
            SmsCode.used == False,  # noqa: E712
        ).update({SmsCode.used: True}, synchronize_session=False)
        db.commit()
        return True

    row = (
        db.query(SmsCode)
        .filter(
            SmsCode.phone == phone,
            SmsCode.purpose == purpose,
            SmsCode.used == False,  # noqa: E712
        )
        .order_by(SmsCode.id.desc())
        .first()
    )
    if not row:
        raise ValueError("请先获取短信验证码")
    if row.expires_at < datetime.now():
        raise ValueError("验证码已过期，请重新获取")
    if row.attempts >= settings.SMS_MAX_ATTEMPTS:
        raise ValueError("验证码错误次数过多，请重新获取")

    if row.code_hash != _hash_code(phone, code):
        row.attempts += 1
        db.commit()
        left = settings.SMS_MAX_ATTEMPTS - row.attempts
        raise ValueError(f"验证码不正确，还可尝试 {max(left, 0)} 次")

    row.used = True
    db.commit()
    return True
