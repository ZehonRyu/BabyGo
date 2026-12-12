"""设备心跳、系统级推送与离线推断。

设计约束（与产品叙事一致）：
- 只保存「最后心跳时间」和推送 token，不含位置、设备标识、通讯录等隐私信息。
- 系统推送只带状态证据（事件类型、时间），不带应用名或使用明细。
- 卸载/长期离线无法由 App 自身上报（卸载后代码不再运行），
  因此用「有 active 承诺但超过阈值无心跳」做服务端推断，标注 inferred=true。
- APNs / 极光未配置时全部优雅降级：心跳照记、WebSocket 照推，只是没有系统级通知。
"""
from __future__ import annotations

import json
import threading
import time
from datetime import datetime, timedelta
from typing import Iterable

from sqlalchemy.orm import Session

from app.core.config import settings
from app.db.session import SessionLocal
from app.models.bond import Bond, Commitment, DeviceToken, BondEvent
from app.services import push as push_service

_stop = threading.Event()
_thread: threading.Thread | None = None

# 极光鉴权缓存
_jpush_token: str | None = None
_jpush_token_exp = 0.0
# APNs JWT 缓存
_apns_jwt: str | None = None
_apns_jwt_exp = 0.0


# ---------- 心跳 ----------

def touch(db: Session, user_id: int, platform: str, token: str) -> None:
    """登记/刷新设备 token 与最后心跳时间。"""
    row = db.query(DeviceToken).filter(
        DeviceToken.user_id == user_id,
        DeviceToken.platform == platform,
        DeviceToken.token == token,
    ).first()
    now = datetime.utcnow()
    if row:
        row.last_seen_at = now
    else:
        db.add(DeviceToken(user_id=user_id, platform=platform, token=token, last_seen_at=now))
    db.commit()


def heartbeat(db: Session, user_id: int) -> None:
    """纯心跳：更新该用户所有设备 token 的 last_seen_at。"""
    rows = db.query(DeviceToken).filter(DeviceToken.user_id == user_id).all()
    if not rows:
        return
    now = datetime.utcnow()
    for row in rows:
        row.last_seen_at = now
    db.commit()


# ---------- 系统级推送 ----------

def _jpush_auth() -> str | None:
    global _jpush_token, _jpush_token_exp
    if not settings.JPUSH_ENABLED or not settings.JPUSH_APP_KEY or not settings.JPUSH_MASTER_SECRET:
        return None
    if _jpush_token and time.time() < _jpush_token_exp - 60:
        return _jpush_token
    try:
        import base64
        import requests
        cred = base64.b64encode(
            f"{settings.JPUSH_APP_KEY}:{settings.JPUSH_MASTER_SECRET}".encode()
        ).decode()
        resp = requests.post(
            "https://api.jpush.cn/v3/auth",
            headers={"Authorization": f"Basic {cred}"},
            timeout=10,
        )
        if resp.status_code == 200:
            data = resp.json()
            _jpush_token = data.get("token")
            _jpush_token_exp = time.time() + int(data.get("expires_in", 3600))
            return _jpush_token
    except Exception:
        pass
    return None


def _send_android(token: str, payload: dict) -> bool:
    auth = _jpush_auth()
    if not auth:
        return False
    try:
        import requests
        body = {
            "platform": "android",
            "audience": {"registration_id": [token]},
            "notification": {
                "android": {
                    "alert": payload.get("message", "自律动态更新"),
                    "extras": payload,
                }
            },
        }
        resp = requests.post(
            f"https://api.jpush.cn/v3/push",
            headers={"Authorization": f"Bearer {auth}", "Content-Type": "application/json"},
            json=body,
            timeout=10,
        )
        return resp.status_code == 200
    except Exception:
        return False


def _apns_jwt() -> str | None:
    global _apns_jwt, _apns_jwt_exp
    if not settings.APNS_ENABLED or not settings.APNS_KEY_PATH:
        return None
    if _apns_jwt and time.time() < _apns_jwt_exp - 60:
        return _apns_jwt
    try:
        import jwt
        with open(settings.APNS_KEY_PATH, "r", encoding="utf-8") as fh:
            key = fh.read()
        now = int(time.time())
        token = jwt.encode(
            {"iss": settings.APNS_TEAM_ID, "iat": now},
            key,
            algorithm="ES256",
            headers={"kid": settings.APNS_KEY_ID},
        )
        _apns_jwt = token
        _apns_jwt_exp = now + 3600
        return token
    except Exception:
        return None


def _send_ios(token: str, payload: dict) -> bool:
    auth = _apns_jwt()
    if not auth or not settings.APNS_BUNDLE_ID:
        return False
    try:
        import requests
        host = "api.sandbox.push.apple.com" if settings.APNS_SANDBOX else "api.push.apple.com"
        headers = {
            "authorization": f"bearer {auth}",
            "apns-topic": settings.APNS_BUNDLE_ID,
            "apns-push-type": "alert",
            "content-type": "application/json",
        }
        apns_body = {
            "aps": {"alert": {"title": "自律动态", "body": payload.get("message", "状态有更新")}},
            "bond_event": payload,
        }
        resp = requests.post(
            f"https://{host}/3/device/{token}",
            headers=headers,
            data=json.dumps(apns_body),
            timeout=10,
        )
        # 410 = token 失效（App 已卸载）——删除该 token
        if resp.status_code == 410:
            db = SessionLocal()
            try:
                db.query(DeviceToken).filter(DeviceToken.token == token).delete(synchronize_session=False)
                db.commit()
            finally:
                db.close()
        return resp.status_code == 200
    except Exception:
        return False


def notify_system(user_ids: Iterable[int], payload: dict) -> int:
    """给指定用户的所有登记设备发系统推送；返回成功条数。失败静默。"""
    db = SessionLocal()
    sent = 0
    try:
        ids = list({int(u) for u in user_ids if u is not None})
        if not ids:
            return 0
        tokens = db.query(DeviceToken).filter(DeviceToken.user_id.in_(ids)).all()
        for row in tokens:
            ok = _send_ios(row.token, payload) if row.platform == "ios" else _send_android(row.token, payload)
            if ok:
                sent += 1
    except Exception:
        pass
    finally:
        db.close()
    return sent


# ---------- 离线推断 ----------

def _infer_offline() -> None:
    """扫描有 active 承诺但长期无心跳的被监督方，记一条 inferred uninstall 事件。"""
    db = SessionLocal()
    try:
        cutoff = datetime.utcnow() - timedelta(hours=settings.DEVICE_OFFLINE_HOURS)
        # 找一个 bond 下存在 active 承诺、且被监督方账号的心跳全部过期
        active = db.query(Commitment).filter(Commitment.status == "active").all()
        seen_bonds: set[int] = set()
        for c in active:
            bond = db.query(Bond).filter(Bond.id == c.bond_id).first()
            if not bond or bond.id in seen_bonds or not bond.status:
                continue
            # 需要盯心跳的对象：家庭关系是执行端（孩子档案没有账号，跳过），
            # 对等关系是关系里的所有人
            from app.crud.bond import member_rows
            rows = member_rows(db, bond.id)
            if bond.kind == "peer":
                watch_ids = [m.user_id for m in rows]
            else:
                watch_ids = [m.user_id for m in rows if m.role == "ward"]
            if not watch_ids:
                continue
            tokens = db.query(DeviceToken).filter(DeviceToken.user_id.in_(watch_ids)).all()
            if not tokens:
                continue  # 从未登记过推送，不做推断，避免误报
            latest = max((t.last_seen_at for t in tokens if t.last_seen_at), default=None)
            if latest and latest < cutoff:
                seen_bonds.add(bond.id)
                # 避免短时间重复推断：24h 内已有 inferred uninstall 就跳过
                recent = db.query(BondEvent).filter(
                    BondEvent.bond_id == bond.id,
                    BondEvent.event_type == "uninstall",
                    BondEvent.created_at >= datetime.utcnow() - timedelta(hours=settings.DEVICE_OFFLINE_HOURS),
                ).first()
                if recent:
                    continue
                import json as _json
                ev = BondEvent(
                    bond_id=bond.id,
                    commitment_id=c.id,
                    event_type="uninstall",
                    actor_type="system",
                    detail_json=_json.dumps({"inferred": True, "reason": "heartbeat_timeout"}),
                )
                db.add(ev)
                db.commit()
                payload = {
                    "type": "bond_event",
                    "event_type": "uninstall",
                    "bond_id": bond.id,
                    "inferred": True,
                    "at": datetime.utcnow().isoformat(),
                }
                push_service.notify_bond_members(db, bond, payload)
                # 系统级推送：这个孩子的定规则者（孩子档案本身没有账号）
                from app.crud.bond import member_user_ids
                targets = member_user_ids(db, bond)
                if targets:
                    payload["message"] = "对方疑似卸载/长期离线，承诺状态需留意"
                    notify_system(targets, payload)
    except Exception:
        pass
    finally:
        db.close()


def _loop() -> None:
    interval = max(60, settings.DEVICE_MONITOR_INTERVAL)
    while not _stop.wait(interval):
        _infer_offline()


def start_monitor() -> None:
    global _thread
    if _thread and _thread.is_alive():
        return
    _stop.clear()
    _thread = threading.Thread(target=_loop, name="device-monitor", daemon=True)
    _thread.start()
