"""小星的记忆：按家长隔离，落在 MySQL assistant_memory 表。

只保存三类信息：

1. `recent`：最近几轮说了什么、做了什么（用于「再来一次」「和刚才一样」）；
2. `aliases`：用户纠正过的说法（「不是阅读，是练琴」→ 记住「阅读」对应「练钢琴」）；
3. `last_child_id`：上次在说哪个孩子（家长有多娃时不必每次点名）。

不存任何敏感信息，也不会跨家长串数据。库不可用时降级为空记忆，不影响主流程。
若仍存在旧版 JSON 文件，首次读取时会自动迁入数据库，然后不再依赖该文件。
"""

import json
import logging
import os
import threading
import time
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session
from sqlalchemy.orm.attributes import flag_modified

from app.db.session import SessionLocal
from app.models.assistant_memory import AssistantMemory

logger = logging.getLogger(__name__)

_BASE_DIR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_LEGACY_PATH = os.path.join(_BASE_DIR, "data", "assistant_memory.json")

_MAX_RECENT = 12
_MAX_ALIASES = 120

_lock = threading.Lock()
_migrated_legacy = False


def _as_list(value: Any) -> List[dict]:
    if not isinstance(value, list):
        return []
    return [item for item in value if isinstance(item, dict)]


def _as_dict(value: Any) -> Dict[str, str]:
    if not isinstance(value, dict):
        return {}
    out: Dict[str, str] = {}
    for key, target in value.items():
        phrase = str(key or "").strip()
        dest = str(target or "").strip()
        if phrase and dest:
            out[phrase] = dest
    return out


def _load_legacy() -> Dict[str, Any]:
    try:
        with open(_LEGACY_PATH, "r", encoding="utf-8") as f:
            raw = json.load(f)
        return raw if isinstance(raw, dict) else {}
    except FileNotFoundError:
        return {}
    except Exception:
        logger.warning("legacy assistant_memory.json unreadable, skip import")
        return {}


class _Store:
    def _session(self) -> Session:
        return SessionLocal()

    def _row(self, db: Session, parent_id: int) -> AssistantMemory:
        global _migrated_legacy
        row = db.query(AssistantMemory).filter(AssistantMemory.parent_id == parent_id).first()
        if row is None:
            row = AssistantMemory(parent_id=parent_id, recent=[], aliases={}, last_child_id=None)
            if not _migrated_legacy:
                legacy = _load_legacy().get(str(parent_id))
                if isinstance(legacy, dict):
                    row.recent = _as_list(legacy.get("recent"))[-_MAX_RECENT:]
                    row.aliases = _as_dict(legacy.get("aliases"))
                    row.last_child_id = legacy.get("last_child_id")
            db.add(row)
            db.flush()
        if not _migrated_legacy:
            # 仅尝试一次把旧文件里「库中尚无记录」的家长迁入
            self._import_legacy_others(db, parent_id)
            _migrated_legacy = True
        return row

    def _import_legacy_others(self, db: Session, current_id: int) -> None:
        legacy = _load_legacy()
        if not legacy:
            return
        try:
            existing = {
                item.parent_id
                for item in db.query(AssistantMemory.parent_id).all()
            }
            for key, payload in legacy.items():
                try:
                    pid = int(key)
                except (TypeError, ValueError):
                    continue
                if pid == current_id or pid in existing or not isinstance(payload, dict):
                    continue
                db.add(
                    AssistantMemory(
                        parent_id=pid,
                        recent=_as_list(payload.get("recent"))[-_MAX_RECENT:],
                        aliases=_as_dict(payload.get("aliases")),
                        last_child_id=payload.get("last_child_id"),
                    )
                )
            db.flush()
        except Exception:
            logger.warning("legacy assistant memory import failed", exc_info=True)

    def snapshot(self, parent_id: int) -> Dict[str, Any]:
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                recent = _as_list(item.recent)
                return {
                    "recent": recent[-5:],
                    "aliases": _as_dict(item.aliases),
                    "last_child_id": item.last_child_id,
                }
            except Exception:
                logger.warning("assistant memory snapshot failed", exc_info=True)
                return {"recent": [], "aliases": {}, "last_child_id": None}
            finally:
                db.close()

    def last(self, parent_id: int) -> Optional[dict]:
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                recent = _as_list(item.recent)
                return recent[-1] if recent else None
            except Exception:
                logger.warning("assistant memory last() failed", exc_info=True)
                return None
            finally:
                db.close()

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
            db = self._session()
            try:
                item = self._row(db, parent_id)
                recent = _as_list(item.recent)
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
                item.recent = recent[-_MAX_RECENT:]
                flag_modified(item, "recent")
                if child_id is not None:
                    item.last_child_id = child_id
                db.commit()
            except Exception:
                db.rollback()
                logger.warning("assistant memory remember failed", exc_info=True)
            finally:
                db.close()

    def mark_applied(self, parent_id: int, summary: str = "") -> None:
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                recent = _as_list(item.recent)
                if recent:
                    recent[-1]["applied"] = True
                    if summary:
                        recent[-1]["summary"] = summary[:120]
                    item.recent = [dict(x) for x in recent]
                    flag_modified(item, "recent")
                    db.commit()
            except Exception:
                db.rollback()
                logger.warning("assistant memory mark_applied failed", exc_info=True)
            finally:
                db.close()

    def learn_alias(self, parent_id: int, phrase: str, target: str) -> None:
        phrase = (phrase or "").strip()
        target = (target or "").strip()
        if len(phrase) < 1 or len(target) < 1:
            return
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                aliases = _as_dict(item.aliases)
                aliases[phrase[:30]] = target[:40]
                if len(aliases) > _MAX_ALIASES:
                    for key in list(aliases.keys())[: len(aliases) - _MAX_ALIASES]:
                        aliases.pop(key, None)
                item.aliases = aliases
                flag_modified(item, "aliases")
                db.commit()
            except Exception:
                db.rollback()
                logger.warning("assistant memory learn_alias failed", exc_info=True)
            finally:
                db.close()

    def alias_for(self, parent_id: int, text: str) -> Optional[str]:
        """用户说过的某个说法，被纠正到哪个任务名。"""
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                aliases = _as_dict(item.aliases)
                best = None
                for phrase, target in aliases.items():
                    if phrase and phrase in text:
                        if best is None or len(phrase) > len(best[0]):
                            best = (phrase, target)
                return best[1] if best else None
            except Exception:
                logger.warning("assistant memory alias_for failed", exc_info=True)
                return None
            finally:
                db.close()

    def alias_pairs(self, parent_id: int) -> Dict[str, str]:
        with _lock:
            db = self._session()
            try:
                item = self._row(db, parent_id)
                return _as_dict(item.aliases)
            except Exception:
                logger.warning("assistant memory alias_pairs failed", exc_info=True)
                return {}
            finally:
                db.close()


store = _Store()
