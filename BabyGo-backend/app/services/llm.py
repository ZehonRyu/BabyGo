"""大模型调用的唯一出口。

之前每处调用都自己拼 `/v1/messages` 的 payload，结果是：
配了 OpenAI 兼容的中转就直接 404，而且异常被上层吞掉，界面照常出东西，
只是变成「规则兜底」——看起来能用，其实模型一直没接上。

这里两种协议都认：

- `AI_API_STYLE=auto`（默认）：先用 OpenAI 兼容的 `/v1/chat/completions`，
  400/404/405 时自动换 `/v1/messages`；成功过的协议会被记住，后面的请求不再重试。
- 也可以显式写 `openai` 或 `anthropic`，省掉那一次探测。

返回的永远是纯文本；失败抛异常，由调用方决定是降级还是报错。
"""

from __future__ import annotations

import logging
from typing import Dict, List, Optional, Tuple

import httpx

from app.core.config import settings

logger = logging.getLogger(__name__)

# 成功过的协议记在这里：(base_url, model) -> style
_resolved: Dict[Tuple[str, str], str] = {}

_STYLE_OPENAI = "openai"
_STYLE_ANTHROPIC = "anthropic"


def _base() -> str:
    return (settings.AI_BASE_URL or "").rstrip("/")


def _style() -> Optional[str]:
    raw = (getattr(settings, "AI_API_STYLE", None) or "auto").strip().lower()
    if raw in (_STYLE_OPENAI, _STYLE_ANTHROPIC):
        return raw
    return None


def _split_data_url(url: str) -> Tuple[str, str]:
    """data:image/jpeg;base64,xxx -> (image/jpeg, xxx)。非 data URL 原样返回。"""
    if not url.startswith("data:"):
        return "image/jpeg", url
    header, _, data = url.partition(",")
    media_type = header[5:].split(";")[0] or "image/jpeg"
    return media_type, data


def _openai_payload(system: str, user: str, max_tokens: int, temperature: float,
                    model: str, images: Optional[List[str]] = None) -> dict:
    content = user
    if images:
        content = [{"type": "text", "text": user}] + [
            {"type": "image_url", "image_url": {"url": url, "detail": "high"}}
            for url in images
        ]
    return {
        "model": model,
        "max_tokens": max_tokens,
        "temperature": temperature,
        "messages": [
            {"role": "system", "content": system},
            {"role": "user", "content": content},
        ],
    }


def _anthropic_payload(system: str, user: str, max_tokens: int, temperature: float,
                       model: str, images: Optional[List[str]] = None) -> dict:
    content = user
    if images:
        blocks = [{"type": "text", "text": user}]
        for url in images:
            media_type, data = _split_data_url(url)
            blocks.append({
                "type": "image",
                "source": {"type": "base64", "media_type": media_type, "data": data},
            })
        content = blocks
    return {
        "model": model,
        "max_tokens": max_tokens,
        "temperature": temperature,
        "system": system,
        "messages": [{"role": "user", "content": content}],
    }


def _openai_text(data: dict) -> str:
    choices = data.get("choices") or []
    if not choices:
        return ""
    message = choices[0].get("message") or {}
    content = message.get("content")
    if isinstance(content, str):
        return content.strip()
    # 少数中转会把 content 拆成 [{type:text,text:...}]
    if isinstance(content, list):
        return "".join(
            part.get("text", "") for part in content if isinstance(part, dict)
        ).strip()
    return ""


def _anthropic_text(data: dict) -> str:
    return "".join(
        block.get("text", "")
        for block in data.get("content", [])
        if isinstance(block, dict) and block.get("type") == "text"
    ).strip()


async def chat(
    system: str,
    user: str,
    *,
    max_tokens: int = 600,
    temperature: float = 0.1,
    model: Optional[str] = None,
    images: Optional[List[str]] = None,
) -> Optional[str]:
    """返回模型正文；没配 key 返回 None；网络/协议错误抛异常。

    images 传 data URL 列表时走多模态 payload；模型不支持就让它抛，调用方降级。
    """
    if not settings.AI_API_KEY:
        return None
    base = _base()
    if not base:
        return None

    model = model or settings.AI_MODEL
    forced = _style()
    cached = _resolved.get((base, model))
    order = [forced] if forced else ([cached] if cached else [_STYLE_OPENAI, _STYLE_ANTHROPIC])

    last_error: Optional[Exception] = None
    async with httpx.AsyncClient(timeout=settings.AI_TIMEOUT_SECONDS) as client:
        for style in order:
            if style == _STYLE_OPENAI:
                url = f"{base}/v1/chat/completions"
                payload = _openai_payload(system, user, max_tokens, temperature, model, images)
                headers = {
                    "content-type": "application/json",
                    "authorization": f"Bearer {settings.AI_API_KEY}",
                }
            else:
                url = f"{base}/v1/messages"
                payload = _anthropic_payload(system, user, max_tokens, temperature, model, images)
                headers = {
                    "content-type": "application/json",
                    "x-api-key": settings.AI_API_KEY,
                    "authorization": f"Bearer {settings.AI_API_KEY}",
                    "anthropic-version": "2023-06-01",
                }
            try:
                resp = await client.post(url, json=payload, headers=headers)
                if resp.status_code in (400, 404, 405, 422) and not forced:
                    # 协议不对，换一种再试
                    last_error = RuntimeError(f"{style} {resp.status_code}: {resp.text[:160]}")
                    continue
                resp.raise_for_status()
                data = resp.json()
            except httpx.HTTPStatusError as exc:
                last_error = exc
                # 鉴权/额度问题换协议也没用，直接抛
                if exc.response is not None and exc.response.status_code in (401, 403, 429):
                    raise
                continue
            except Exception as exc:  # 网络、解析
                last_error = exc
                continue

            text = _openai_text(data) if style == _STYLE_OPENAI else _anthropic_text(data)
            _resolved[(base, model)] = style
            if not text:
                # 推理型模型可能把正文放在 reasoning_content 里；max_tokens 又被思维链吃光
                message = ((data.get("choices") or [{}])[0].get("message") or {})
                text = str(message.get("reasoning_content") or "").strip()
            if not text:
                raise RuntimeError("模型返回了空内容")
            return text

    if last_error:
        raise last_error
    return None


async def chat_verbose(
    system: str,
    user: str,
    *,
    max_tokens: int = 600,
    temperature: float = 0.1,
) -> Tuple[Optional[str], Optional[str]]:
    """给设置页自检用：(正文, 错误描述)。不抛异常。"""
    try:
        text = await chat(system, user, max_tokens=max_tokens, temperature=temperature)
        return text, None
    except Exception as exc:  # noqa: BLE001 - 自检要原文
        logger.warning("llm self-check failed: %s", exc)
        return None, str(exc)[:300]
