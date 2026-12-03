"""小星的记忆：轻量、可持久化、按家长隔离。

只保存三类信息，全部落在本地 JSON 文件里，重启后仍然记得：

1. `recent`：最近几轮说了什么、做了什么（用于「再来一次」「和刚才一样」）；
2. `aliases`：用户纠正过的说法（「不是阅读，是练琴」→ 记住「阅读」对应「练钢琴」）；
3. `last_child_id`：上次在说哪个孩子（家长有多娃时不必每次点名）。

不存任何敏感信息，也不会跨家长串数据。文件损坏时自动重建，绝不影响主流程。
"""

import json
import os
import threading
import time
from typing import Any, Dict, List, Optional

_BASE_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_PATH = os.path.join(_BASE_DIR, "data", "assistant_memory.json")

_MAX_RECENT = 12
_MAX_ALIASES = 120

_lock = threading.Lock()


def _empty() -> Dict[str, Any]:
    return {}


class _Store:
    def __init__(self, path: str = _PATH) -> None:
        self.path = path
        self._data: Dict[str, Any] = {}
        self._loaded = False

    # ---------- 读写 ----------
    def _load(self) -> None:
        if self._loaded:
            return
        self._loaded = True
        try:
            with open(self.path, "r", encoding="utf-8") as f:
                raw = json.load(f)
            if isinstance(raw, dict):
                self._data = raw
        except FileNotFoundError:
            self._data = {}
        except Exception:
            # 文件坏了就当没有，不要让助手整体不可用
            self._data = {}

    def _save(self) -> None:
        try:
            os.makedirs(os.path.dirname(self.path), exist_ok=True)
            tmp = self.path + ".tmp"
            with open(tmp, "w", encoding="utf-8") as f:
                json.dump(self._data, f, ensure_ascii=False, indent=1)
            os.replace(tmp, self.path)
        except Exception:
            pass

    def _user(self, parent_id: int) -> Dict[str, Any]:
        self._load()
        key = str(parent_id)
        item = self._data.get(key)
        if not isinstance(item, dict):
            item = {}
            self._data[key] = item
        item.setdefault("recent", [])
        item.setdefault("aliases", {})
        return item

    # ---------- 对外 ----------
    def snapshot(self, parent_id: int) -> Dict[str, Any]:
        with _lock:
            item = self._user(parent_id)
            recent: List[dict] = [r for r in item.get("recent", []) if isinstance(r, dict)]
            return {
                "recent": recent[-5:],
                "aliases": dict(item.get("aliases", {})),
                "last_child_id": item.get("last_child_id"),
            }

    def last(self, parent_id: int) -> Optional[dict]:
        with _lock:
            item = self._user(parent_id)
            recent = [r for r in item.get("recent", []) if isinstance(r, dict)]
            return recent[-1] if recent else None

    def remember(
        self,
        parent_id: int,
        text: str,
        intent: str,
        child_id: Optional[int],
        summary: str = "",
        source: str = "rule",
        applied: bool = False,
        task_id: Optional[int] = None,
    ) -> None:
        with _lock:
            item = self._user(parent_id)
            recent: List[dict] = list(item.get("recent", []))
            recent.append(
                {
                    "text": text[:120],
                    "intent": intent,
                    "child_id": child_id,
                    "task_id": task_id,
                    "summary": summary[:120],
                    "source": source,
                    "applied": applied,
                    "ts": int(time.time()),
                }
            )
            item["recent"] = recent[-_MAX_RECENT:]
            if child_id is not None:
                item["last_child_id"] = child_id
            self._save()

    def mark_applied(self, parent_id: int, summary: str = "") -> None:
        with _lock:
            item = self._user(parent_id)
            recent: List[dict] = list(item.get("recent", []))
            if recent:
                recent[-1]["applied"] = True
                if summary:
                    recent[-1]["summary"] = summary[:120]
                item["recent"] = recent
                self._save()

    def learn_alias(self, parent_id: int, phrase: str, target: str) -> None:
        phrase = (phrase or "").strip()
        target = (target or "").strip()
        if len(phrase) < 1 or len(target) < 1:
            return
        with _lock:
            item = self._user(parent_id)
            aliases: Dict[str, str] = dict(item.get("aliases") or {})
            aliases[phrase[:30]] = target[:40]
            if len(aliases) > _MAX_ALIASES:
                for key in list(aliases.keys())[: len(aliases) - _MAX_ALIASES]:
                    aliases.pop(key, None)
            item["aliases"] = aliases
            self._save()

    def alias_for(self, parent_id: int, text: str) -> Optional[str]:
        """用户说过的某个说法，被纠正到哪个任务名。"""
        with _lock:
            item = self._user(parent_id)
            aliases: Dict[str, str] = item.get("aliases") or {}
            best = None
            for phrase, target in aliases.items():
                if phrase and phrase in text:
                    if best is None or len(phrase) > len(best[0]):
                        best = (phrase, target)
            return best[1] if best else None

    def alias_pairs(self, parent_id: int) -> Dict[str, str]:
        with _lock:
            item = self._user(parent_id)
            return dict(item.get("aliases") or {})


store = _Store()
