"""App 版本检查 / 下载信息（公开接口，供客户端自更新）"""
import json
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.crud.habit import get_system_value

router = APIRouter(prefix="/api/app", tags=["app"])

_BASE_DIR = Path(__file__).resolve().parents[2]
RELEASE_DIR = _BASE_DIR / "data" / "releases"
APK_NAME = "app-release.apk"


def _release_meta() -> dict:
    meta_path = RELEASE_DIR / "release.json"
    if not meta_path.is_file():
        return {}
    try:
        data = json.loads(meta_path.read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else {}
    except Exception:
        return {}


@router.get("/version")
def get_app_version(request: Request, db: Session = Depends(get_db)):
    meta = _release_meta()
    latest_version = str(meta.get("latest_version") or get_system_value(db, "app_latest_version", "1.2.0") or "1.2.0")
    latest_build = int(meta.get("latest_build") or get_system_value(db, "app_latest_build", "3") or "3")
    min_supported = int(meta.get("min_supported_build") or get_system_value(db, "app_min_supported_build", "1") or "1")
    force_raw = meta.get("force_update", get_system_value(db, "app_force_update", "false"))
    if isinstance(force_raw, bool):
        force_update = force_raw
    else:
        force_update = str(force_raw or "false").lower() in ("1", "true", "yes", "on")
    apk_url = str(meta.get("apk_url") or get_system_value(db, "app_apk_url", "") or "").strip()
    if not apk_url and (RELEASE_DIR / APK_NAME).is_file():
        apk_url = str(request.base_url).rstrip("/") + "/api/app/download"
    release_notes = str(meta.get("release_notes") or get_system_value(db, "app_release_notes", "体验优化与稳定性提升") or "")
    sha256 = str(meta.get("sha256") or "").strip().lower() or None

    return {
        "platform": "android",
        "latest_version": latest_version,
        "latest_build": latest_build,
        "min_supported_build": min_supported,
        "force_update": force_update,
        "apk_url": apk_url,
        "release_notes": release_notes,
        "has_package": (RELEASE_DIR / APK_NAME).is_file(),
        "sha256": sha256,
    }


@router.get("/download")
def download_apk():
    path = RELEASE_DIR / APK_NAME
    if not path.is_file():
        raise HTTPException(status_code=404, detail="还没有上传可下载的安装包")
    return FileResponse(
        path,
        media_type="application/vnd.android.package-archive",
        filename=APK_NAME,
    )
