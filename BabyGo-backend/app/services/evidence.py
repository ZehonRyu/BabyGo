"""证据打卡的 AI 判定。

只做一件事：拿「承诺任务 + 一句话说明 + 照片/自拍」判这件事有没有做到。
判不清就落「不确定」，绝不替用户脑补。模型、协议、密钥都走 services.llm 的唯一出口。
"""
import json
import mimetypes
import os
import re
from pathlib import Path
from typing import List, Optional
from urllib.parse import unquote, urlparse

from app.core.config import settings
from app.services.llm import chat

_UPLOAD_DIR = Path(__file__).resolve().parents[2] / "data" / "uploads"
_MAX_IMAGES = 3

_EVIDENCE_SYSTEM = """你是「小成长星」的证据判定员。用户拿一张照片或自拍，加上一句说明，
请你判断照片是否**直接证明**他完成了之前承诺的那件事。

必须严格遵守：
1. 只有照片直接呈现承诺动作已经完成，才判 pass。只拍到相关物品、只拍到人脸、只写「我做了」都不算。
2. 自拍只有在承诺本身就是「到场 / 出门 / 出镜 / 站在某处」这类事情时才算证据；其余自拍一律不算。
3. 看不清、与承诺无关、没有照片，判 uncertain；不要猜，也不要因为用户说做了就判 pass。
4. 置信度 0 到 1。犹豫就往低了打，并写一句不超过 50 字的人话理由。
5. 只输出 JSON，不要别的文字：{"verdict":"pass|fail|uncertain","confidence":0.0,"reason":"一句话"}"""


def _to_data_url(raw: str) -> Optional[str]:
    """只接受本系统上传目录里的图片，避免模型服务被当成任意 URL 抓取器。"""
    if not raw:
        return None
    parsed = urlparse(raw)
    path = unquote(parsed.path if parsed.scheme in ("http", "https") else raw)
    if not path.startswith("/uploads/"):
        return None
    name = os.path.basename(path)
    if not name or name in (".", ".."):
        return None
    file = (_UPLOAD_DIR / name).resolve()
    if not str(file).startswith(str(_UPLOAD_DIR.resolve())) or not file.is_file():
        return None
    data = file.read_bytes()
    if not data:
        return None
    media_type = mimetypes.guess_type(name)[0] or "image/jpeg"
    import base64

    return f"data:{media_type};base64,{base64.b64encode(data).decode('ascii')}"


def _extract_json(text: Optional[str]) -> Optional[dict]:
    if not text:
        return None
    raw = re.sub(r"^```(?:json)?", "", text.strip()).strip()
    raw = re.sub(r"```$", "", raw).strip()
    for candidate in (raw, *_json_blocks(raw)):
        try:
            obj = json.loads(candidate)
            if isinstance(obj, dict):
                return obj
        except Exception:
            continue
    return None


def _json_blocks(text: str):
    depth, start = 0, -1
    for i, ch in enumerate(text):
        if ch == "{":
            if depth == 0:
                start = i
            depth += 1
        elif ch == "}" and depth > 0:
            depth -= 1
            if depth == 0 and start >= 0:
                yield text[start:i + 1]
                start = -1


async def judge_evidence(promise_text: str, caption: str, image_urls: List[str]) -> dict:
    """返回 status=pass/fail/uncertain，reason 是给用户和监督者看的。"""
    urls = [_to_data_url(u) for u in (image_urls or [])[:_MAX_IMAGES]]
    urls = [u for u in urls if u]
    if not urls:
        return {
            "status": "uncertain",
            "confidence": 0.0,
            "reason": "没有可判定的照片，AI 不能确认是否做到。",
            "engine": "none",
        }

    user_text = (
        f"承诺任务：{promise_text or '（没有具体承诺）'}\n"
        f"用户说明：{caption or '（没有说明）'}\n"
        f"照片数量：{len(urls)}"
    )
    try:
        reply = await chat(
            _EVIDENCE_SYSTEM,
            user_text,
            max_tokens=300,
            temperature=0.0,
            model=settings.AI_VISION_MODEL or settings.AI_MODEL,
            images=urls,
        )
    except Exception as exc:  # 模型不支持看图 / 额度 / 网络，统一降级
        return {
            "status": "uncertain",
            "confidence": 0.0,
            "reason": f"AI 暂时看不了这张照片（{str(exc)[:60]}），请监督者确认。",
            "engine": "unavailable",
        }

    obj = _extract_json(reply)
    if not obj:
        return {
            "status": "uncertain",
            "confidence": 0.0,
            "reason": "AI 没给出明确结论，请监督者确认。",
            "engine": "invalid",
        }

    verdict = str(obj.get("verdict") or obj.get("result") or "").strip().lower()
    if verdict in ("pass", "done", "true", "yes", "做到", "完成"):
        status = "pass"
    elif verdict in ("fail", "false", "no", "没做到", "未完成"):
        status = "fail"
    else:
        status = "uncertain"

    try:
        confidence = float(obj.get("confidence", 0))
    except (TypeError, ValueError):
        confidence = 0.0
    confidence = max(0.0, min(1.0, confidence))
    reason = str(obj.get("reason") or "").strip()[:200] or {
        "pass": "照片与承诺一致。",
        "fail": "照片没有显示承诺动作已经完成。",
        "uncertain": "照片不足以判断，请监督者确认。",
    }[status]

    return {
        "status": status,
        "confidence": round(confidence, 2),
        "reason": reason,
        "engine": "vision",
    }
