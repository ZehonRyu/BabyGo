from fastapi import APIRouter, Depends, HTTPException, Query, WebSocket, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.middleware.auth import JWTBearer, get_current_parent_user
from app.models.bond import DeviceToken
from app.services.push import websocket_endpoint
from app.services import device_monitor

router = APIRouter(tags=["push"])
jwt_bearer = JWTBearer()


class DeviceTokenIn(BaseModel):
    platform: str = Field(..., pattern="^(ios|android)$")
    token: str = Field(..., min_length=4, max_length=512)


@router.post("/api/device/token", status_code=status.HTTP_201_CREATED, dependencies=[Depends(jwt_bearer)])
def register_device_token(
    data: DeviceTokenIn,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """登记系统推送 token。WebSocket 之外的 APNs / 厂商推送预留入口。"""
    existing = db.query(DeviceToken).filter(
        DeviceToken.user_id == current_user.id,
        DeviceToken.platform == data.platform,
        DeviceToken.token == data.token,
    ).first()
    from datetime import datetime
    if not existing:
        db.add(DeviceToken(
            user_id=current_user.id,
            platform=data.platform,
            token=data.token,
            last_seen_at=datetime.utcnow(),
        ))
        db.commit()
    else:
        device_monitor.touch(db, current_user.id, data.platform, data.token)
    return {"ok": True}


@router.post("/api/device/heartbeat", dependencies=[Depends(jwt_bearer)])
def device_heartbeat(
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """客户端定期心跳：刷新 last_seen_at，用于服务端推断长期离线/疑似卸载。"""
    device_monitor.heartbeat(db, current_user.id)
    return {"ok": True}


@router.delete("/api/device/token", dependencies=[Depends(jwt_bearer)])
def unregister_device_token(
    data: DeviceTokenIn,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    db.query(DeviceToken).filter(
        DeviceToken.user_id == current_user.id,
        DeviceToken.platform == data.platform,
        DeviceToken.token == data.token,
    ).delete(synchronize_session=False)
    db.commit()
    return {"ok": True}


@router.websocket("/ws/bond")
async def bond_ws(websocket: WebSocket, token: str = Query(..., min_length=10)):
    """见证事件实时通道。token 走 query 参数（浏览器 WebSocket 不支持自定义头）。"""
    await websocket_endpoint(websocket, token)
