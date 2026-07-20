"""App 版本检查 / 下载信息（公开接口，供客户端自更新）"""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session
from app.db.session import get_db
from app.crud.habit import get_system_value

router = APIRouter(prefix="/api/app", tags=["app"])


@router.get("/version")
def get_app_version(db: Session = Depends(get_db)):
    return {
        "platform": "android",
        "latest_version": get_system_value(db, "app_latest_version", "1.1.0"),
        "latest_build": int(get_system_value(db, "app_latest_build", "2") or "2"),
        "min_supported_build": int(get_system_value(db, "app_min_supported_build", "1") or "1"),
        "force_update": (get_system_value(db, "app_force_update", "false") or "false").lower()
        in ("1", "true", "yes", "on"),
        "apk_url": get_system_value(db, "app_apk_url", ""),
        "release_notes": get_system_value(db, "app_release_notes", "体验优化与稳定性提升"),
    }
