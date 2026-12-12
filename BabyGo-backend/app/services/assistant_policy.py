"""纯函数：会话角色判断、别名改写、儿童加减星拒绝文案。

不依赖数据库和配置，方便单测锁定行为。
"""

from typing import Any, Dict, Mapping, Optional

KID_SCORE_ADJUST_SAY = "加减星星要爸爸妈妈来哦，我们换件事记吧"
KID_SCORE_ADJUST_HINT = "小朋友不能自己加减星星，请让家长来操作"
KID_SCORE_ADJUST_TITLE = "不能自己加减星星"
KID_SCORE_ADJUST_DETAIL = "小朋友不能调整星星，请让家长来操作"
PARENT_ONLY_DETAIL = "此操作需要家长权限，请让爸爸妈妈来完成"


def session_role(role: Optional[str]) -> str:
    value = (role or "parent").strip().lower()
    if value in ("kid", "child"):
        return "kid"
    if value == "admin":
        return "admin"
    return "parent"


def is_kid_role(role: Optional[str]) -> bool:
    return session_role(role) == "kid"


def apply_aliases(text: str, aliases: Optional[Mapping[str, Any]]) -> str:
    """把已记住的说法立刻替换进原文，让规则解析也能命中目标任务。

    按短语从长到短替换，避免短词抢先切掉更完整的纠正。
    """
    if not text or not aliases:
        return text
    pairs = []
    for phrase, target in aliases.items():
        src = str(phrase or "").strip()
        dest = str(target or "").strip()
        if src and dest:
            pairs.append((src, dest))
    pairs.sort(key=lambda item: len(item[0]), reverse=True)
    out = text
    for src, dest in pairs:
        if src in out:
            out = out.replace(src, dest)
    return out


def refuse_kid_score_adjust(step: Dict[str, Any]) -> Dict[str, Any]:
    """把加减星步骤改成不可执行的拒绝结果，保留确认页提示。"""
    refused = dict(step)
    refused["intent"] = "adjust_score"
    refused["can_execute"] = False
    refused["action"] = None
    refused["say"] = KID_SCORE_ADJUST_SAY
    refused["hint"] = KID_SCORE_ADJUST_HINT
    refused["title"] = KID_SCORE_ADJUST_TITLE
    refused["subtitle"] = KID_SCORE_ADJUST_HINT
    refused["score_text"] = ""
    return refused


def is_score_adjust_step(step: Mapping[str, Any]) -> bool:
    if step.get("intent") == "adjust_score":
        return True
    action = step.get("action")
    if isinstance(action, Mapping) and action.get("type") == "adjust_score":
        return True
    return False
