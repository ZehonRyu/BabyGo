"""图片上传。

COS 仅在配置齐全时启用；当前仓库未引入对象存储 SDK，因此一律走本地目录
`data/uploads/`（已 gitignore），并在响应里标明 `storage=local`、`preview_only=true`，
避免伪装成生产对象存储。
"""

import os
import uuid
from pathlib import Path

from fastapi import APIRouter, Depends, File, HTTPException, Request, UploadFile, status
from fastapi.responses import FileResponse

from app.middleware.auth import get_current_parent_user

router = APIRouter(prefix="/api/upload", tags=["upload"])

_BASE_DIR = Path(__file__).resolve().parents[2]
UPLOAD_DIR = _BASE_DIR / "data" / "uploads"
ALLOWED_TYPES = {
    "image/jpeg": ".jpg",
    "image/jpg": ".jpg",
    "image/png": ".png",
    "image/webp": ".webp",
}
MAX_BYTES = 5 * 1024 * 1024


def _ensure_dir() -> Path:
    UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
    return UPLOAD_DIR


def public_base_url(request: Request) -> str:
    return str(request.base_url).rstrip("/")


@router.post("/image")
async def upload_image(
    request: Request,
    file: UploadFile = File(...),
    current_user=Depends(get_current_parent_user),
):
    content_type = (file.content_type or "").lower().split(";")[0].strip()
    ext = ALLOWED_TYPES.get(content_type)
    if not ext:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="只支持 jpg / png / webp 图片")

    data = await file.read()
    if not data:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="文件是空的")
    if len(data) > MAX_BYTES:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="图片不能超过 5MB")

    filename = f"{current_user.id}_{uuid.uuid4().hex}{ext}"
    path = _ensure_dir() / filename
    path.write_bytes(data)

    url = f"{public_base_url(request)}/uploads/{filename}"
    return {
        "url": url,
        "filename": filename,
        "storage": "local",
        "preview_only": True,
        "message": "已保存到服务器本地预览目录。生产环境请配置对象存储后再启用正式上传。",
    }


@router.get("/local/{filename}", include_in_schema=False)
def get_local_upload_alias(filename: str):
    return _file_response(filename)


def _file_response(filename: str) -> FileResponse:
    safe = os.path.basename(filename)
    path = (_ensure_dir() / safe).resolve()
    if not str(path).startswith(str(UPLOAD_DIR.resolve())) or not path.is_file():
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="文件不存在")
    return FileResponse(path)
