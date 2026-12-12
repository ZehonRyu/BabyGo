"""见证事件推送。

当前通道：WebSocket 长连接（App 在前台/后台保活时即时到达）。
预留通道：device_token 表登记 APNs / 厂商推送 token，后续接系统推送时直接读表即可。

设计约束：
- 推送只带「状态证据」（事件类型、关系 id、时间），不带应用名或使用明细。
- HTTP 同步接口调用 notify_users 时，通过主事件循环线程安全广播。
"""
from __future__ import annotations

import asyncio
from typing import Dict, Iterable, Set

from fastapi import WebSocket, WebSocketDisconnect
from sqlalchemy.orm import Session

from app.utils.security import decode_access_token

# {user_id: set[websocket]}
_connections: Dict[int, Set[WebSocket]] = {}
_loop: asyncio.AbstractEventLoop | None = None


async def connect(websocket: WebSocket, user_id: int) -> None:
    global _loop
    await websocket.accept()
    _loop = asyncio.get_running_loop()
    _connections.setdefault(user_id, set()).add(websocket)


def disconnect(websocket: WebSocket, user_id: int) -> None:
    sockets = _connections.get(user_id)
    if not sockets:
        return
    sockets.discard(websocket)
    if not sockets:
        _connections.pop(user_id, None)


async def _send(user_id: int, payload: dict) -> None:
    for ws in list(_connections.get(user_id, set())):
        try:
            await ws.send_json(payload)
        except Exception:
            disconnect(ws, user_id)


def notify_users(user_ids: Iterable[int], payload: dict) -> int:
    """从任意线程调用；返回已投递的连接数（0 表示该用户当前不在线）。"""
    loop = _loop
    if loop is None or loop.is_closed():
        return 0
    targets = {int(u) for u in user_ids if u is not None}
    count = sum(len(_connections.get(u, set())) for u in targets)
    for uid in targets:
        asyncio.run_coroutine_threadsafe(_send(uid, payload), loop)
    return count


def online_user_ids() -> list[int]:
    return list(_connections.keys())


async def websocket_endpoint(websocket: WebSocket, token: str) -> None:
    """WebSocket 路由：token 放在 query 参数里（浏览器原生 WebSocket 不带自定义头）。"""
    payload = decode_access_token(token)
    if not payload or not payload.get("user_id"):
        await websocket.close(code=1008, reason="invalid token")
        return
    user_id = int(payload["user_id"])
    await connect(websocket, user_id)
    try:
        while True:
            # 客户端心跳；收到任何文本都视为保活。
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    except Exception:
        pass
    finally:
        disconnect(websocket, user_id)


def notify_bond_peer(db: Session, bond, payload: dict) -> int:
    """推给关系里的其他成员。家庭关系里孩子档案没有账号，只会命中成年人。"""
    from app.crud.bond import member_user_ids

    return notify_users(member_user_ids(db, bond), payload)


def notify_bond_members(db: Session, bond, payload: dict) -> int:
    """推给关系全部成员（定规则的一端 + 执行端账号），在线的才收到。"""
    from app.crud.bond import member_user_ids

    return notify_users(member_user_ids(db, bond), payload)


def notify_system_bond_members(db: Session, bond, payload: dict) -> int:
    """系统级推送（APNs/厂商）给关系双方，覆盖 App 被杀/后台的场景。

    只带状态证据，不含应用名或使用明细。未配置推送渠道时静默返回 0。
    """
    from app.crud.bond import member_user_ids
    from app.services.device_monitor import notify_system

    return notify_system(member_user_ids(db, bond), payload)
