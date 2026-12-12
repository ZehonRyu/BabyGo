"""小星对话：气泡里那种「说一句、回一句」的聊天。

和 `/assistant/parse` 的区别：
- parse 是「单句指令 → 结构化动作」，要确认才写库，适合打卡、加星这类操作；
- chat 是「多轮聊天 → 顺带出一个目标草案」，不写库，草案要点「就这么定」才生效。

两条路共用一套安全约束：
1. 模型只提案，写库永远由人点；
2. 孩子不能自己加减星星；
3. 同时最多 3 个目标，超了不新增；
4. 不生成惩罚类目标，奖励只能是星星。
"""

from __future__ import annotations

import json
import logging
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, Request
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.api.goal import MAX_GOALS, _goal_dict, _normalize_draft, _subject_name, _display_title
from app.db.session import get_db
from app.middleware.auth import (
    get_current_parent_user,
    get_request_child_id,
    get_request_role,
)
from app.models.goal import Goal
from app.models.task import DailyCheckRecord, TaskConfig
from app.utils.subject import resolve_subject

logger = logging.getLogger(__name__)
router = APIRouter(prefix="/api/assistant", tags=["assistant-chat"])

MAX_TURNS = 20  # 一屏气泡聊不到这么长，超了就是异常输入

SYSTEM = """你是「小成长星」里的小星，陪家长和孩子把「想做但做不到」的事变成今天能做的一小步。

说话方式：
- 像一个人，不像客服。不超过 3 句，能一句说清就一句。
- 先接住对方那句话，再说你的看法；不要空泛鼓励（「加油」「你可以的」一律不要）。
- 不给大道理，不说教，不重复对方原话。
- 中文口语，不要 markdown，不要列表符号。

你的职责（按顺序判断）：
1. 对方只是聊天、吐槽、问事情 → 正常聊，聊完可以问一句「要不要定个小目标」。
2. 对方明显在说某件想改的事（玩手机、作业、睡觉、运动、读书……）→ 帮他压成一个**今天就能验证**的小目标。
   一次只问一个最关键的问题（多久/几次/什么时间），最多问两句；信息够了就直接给草案。
3. 目标要小到丢人：宁可「每天 10 分钟」也不要「每天 1 小时」。
4. 对方说「少做某件事」时，换成能做到的正向动作：不是「少玩手机」，而是「放下手机后去做的那 20 分钟」。
5. 绝不生成惩罚（罚站、扣星、没收东西），奖励只能是星星，0 到 50。
6. why 写「为什么做」，是给对方看的一句话，不要出现「必须」「禁止」。

输出必须是 JSON，不要代码块：
{"say":"要显示在气泡里的话","draft":null}
或
{"say":"一句话说明你改成了什么","draft":{
  "title":"12 字内的目标名","why":"一句话为什么",
  "kind":"check 或 focus","daily_target":1,"unit":"次",
  "times_per_week":7,"period_days":7,"reward_score":5,
  "first_step":"今天做的具体一件小事"}}

注意：只要 draft 不为 null，say 里不要重复草案内容（界面上会单独显示一张卡）。
"""


class ChatTurn(BaseModel):
    role: str = "user"
    text: str = ""


class ChatRequest(BaseModel):
    messages: list[ChatTurn] = Field(default_factory=list)
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    current: Optional[dict] = None
    role: Optional[str] = None  # 兼容客户端上报，真实角色以会话令牌为准


def _context(db: Session, user_id: int, stype: str, sid: int, role: str) -> str:
    name = _display_title(_subject_name(db, stype, sid, user_id))
    active = db.query(Goal).filter(
        Goal.subject_type == stype,
        Goal.subject_id == sid,
        Goal.status.in_(("active", "pending")),
    ).all()
    now = datetime.now()
    lines = [f"现在是 {now.month} 月 {now.day} 日，星期{'一二三四五六日'[now.weekday()]}。"]

    if stype == "child":
        done = db.query(DailyCheckRecord).filter(
            DailyCheckRecord.subject_type == "child",
            DailyCheckRecord.subject_id == sid,
            DailyCheckRecord.check_time >= now.replace(hour=0, minute=0, second=0, microsecond=0),
        ).count()
        lines.append(f"你在跟一个孩子说话（{name}），今天已经打卡 {done} 次。语气要简单、具体，像大人在旁边说一句。")
        if role == "kid":
            lines.append("他是自己来的，不要让他自己加减星星，也不要让他替别人定目标。")
    else:
        lines.append(f"你在跟 {name} 说话（成年人自己用的成长记录，不是管孩子）。")

    if active:
        lines.append("正在进行的：" + "；".join(
            f"「{g.title}」（{g.daily_target}{g.unit}/天）" for g in active
        ))
    else:
        lines.append("目前没有进行中的目标。")

    if len(active) >= MAX_GOALS:
        lines.append(
            f"已经有 {len(active)} 个目标，到了上限。这次不要给新草案（draft 填 null），"
            "先说清「先结束一个再开新的」。"
        )
    return "\n".join(lines)


def _transcript(messages: list[ChatTurn]) -> str:
    lines = []
    for m in messages[-12:]:
        who = "用户" if (m.role or "user") == "user" else "小星"
        text = (m.text or "").strip()
        if text:
            lines.append(f"{who}：{text}")
    return "\n".join(lines)


# 只是吐槽、没说要做的事：这时候给草案等于「把牢骚做成任务」
_MOOD_ONLY = ("烦", "累", "气", "崩", "难受", "焦虑", "不想", "没劲", "委屈", "哭")
# 「改」不算想改的信号：「老板又改需求」里的改，是别人改，不是用户要改
_WANT = ("我想", "想每天", "打算", "每天", "坚持", "试试", "帮我", "想要", "要改掉", "戒")


def _looks_like_pouring(text: str) -> bool:
    """判断这句话是「倒苦水」还是「想改点什么」。

    有情绪词、又没有想做的动作，就先接住情绪，别急着出草案——
    把「今天上班被气到了」变成一条「每天做一次」的目标，是会被用户骂的。
    """
    t = (text or "").strip()
    if not t or len(t) > 60:
        return False
    has_mood = any(w in t for w in _MOOD_ONLY)
    has_want = any(w in t for w in _WANT)
    return has_mood and not has_want


def _wants_a_goal(text: str) -> bool:
    """这句话像不像「我想改点什么」。

    比 _looks_like_pouring 宽松：既不是倒苦水，又带着具体的动作/频率词，
    就认为用户是想定目标的——这时候他需要的是一张能点的卡，不是一段感想。
    """
    t = (text or "").strip()
    if not t or len(t) > 80:
        return False
    if _looks_like_pouring(t):
        return False
    concrete = ("每天", "睡前", "早上", "晚上", "分钟", "小时", "点", "次", "页",
                "手机", "刷", "读", "书", "跑", "运动", "写", "作业", "睡", "专注")
    return any(w in t for w in concrete)


def _rule_reply(text: str) -> dict:
    """没有模型时的兜底：能出草案就出，出不了就老实接一句，别编。"""
    if _looks_like_pouring(text):
        return {
            "say": "听着就不容易。这会儿不用急着做点什么，想说的话跟我说完就行；"
                   "真想动手改的时候再告我一声。",
            "draft": None,
            "fallback": True,
        }
    draft = _normalize_draft({}, text, "你")
    return {
        "say": "先按这个来，不合适我们再改。",
        "draft": draft,
        "fallback": True,
    }


@router.post("/chat", response_model=dict)
async def chat(data: ChatRequest, request: Request,
               current_user=Depends(get_current_parent_user),
               db: Session = Depends(get_db)):
    stype, sid = resolve_subject(db, current_user.id, data.subject_type, data.subject_id)
    role = get_request_role(request)

    # 孩子会话只能给自己定目标，不能替家长/别的孩子定
    kid_scope = get_request_child_id(request)
    if role == "kid":
        if stype != "child" or (kid_scope is not None and kid_scope != sid):
            stype, sid = "child", kid_scope or sid

    msgs = data.messages[-MAX_TURNS:]
    last_user = ""
    for m in reversed(msgs):
        if (m.role or "user") == "user" and (m.text or "").strip():
            last_user = m.text.strip()
            break

    context = _context(db, current_user.id, stype, sid, role)
    if isinstance(data.current, dict) and data.current.get("title"):
        context += "\n用户手上已经有一张草案：" + json.dumps(
            {k: data.current.get(k) for k in
             ("title", "why", "daily_target", "unit", "period_days", "first_step")},
            ensure_ascii=False,
        ) + "\n他这次说的是修改意见，直接出改好的草案。"

    body = _transcript(msgs)
    result = None
    try:
        from app.api.assistant import _extract_json
        from app.services.llm import chat as llm_chat

        raw = await llm_chat(
            SYSTEM,
            f"{context}\n\n--- 对话 ---\n{body}\n\n只输出 JSON。",
            max_tokens=700,
            temperature=0.6,
        )
        result = _extract_json(raw)

        # 模型偶尔只回一句话（还叫 reply 不叫 say）、把 draft 整个忘了。
        # 这时再要一次，明确告诉它「现在只输出 JSON，把 draft 补上」。
        # 只重试一次：两次都不给就按没草案处理，不跟用户耗着。
        if isinstance(result, dict) and "draft" not in result:
            retry = await llm_chat(
                SYSTEM,
                f"{context}\n\n--- 对话 ---\n{body}\n\n"
                "上一轮你只说了话，没有输出 draft。现在只输出那个 JSON 对象，"
                'draft 必须有值（如果确实不该定目标，就写 "draft":null）。',
                max_tokens=700,
                temperature=0.3,
            )
            again = _extract_json(retry)
            if isinstance(again, dict):
                # 上一轮的话留着，草案用第二次的
                again.setdefault("say", again.get("reply") or result.get("say") or result.get("reply"))
                result = again
    except Exception as exc:  # 网络/额度/格式，一律降级，不让气泡卡住
        logger.warning("assistant chat llm failed: %s", exc)

    if not isinstance(result, dict):
        result = _rule_reply(last_user)

    # 模型有时把这句话叫 reply、有时叫 say（两个文件的提示词历史上不统一），
    # 两个都认。只认一个的后果是整句被丢掉，只剩兜底文案，看起来像它失忆了。
    say = str(result.get("say") or result.get("reply") or "").strip()[:300]
    draft = result.get("draft")

    # 模型只说了一句话、把草案字段整个丢了：用户手上本来就有草案，那就沿用旧的。
    # 不能因为他这一句没给 JSON 就答「想改哪件事」——等于当面失忆。
    # 注意：模型明确写了 "draft": null 时不沿用，那通常是他在说「这事不该有目标」。
    dropped = isinstance(result, dict) and "draft" in result and result.get("draft") is None
    if (not isinstance(draft, dict) and not dropped
            and isinstance(data.current, dict) and data.current.get("title")):
        kept = {k: data.current.get(k) for k in (
            "title", "why", "kind", "daily_target", "unit",
            "times_per_week", "period_days", "reward_score", "first_step",
        )}
        draft = _normalize_draft(kept, last_user, "你")
        if not say:
            say = "还是这张。哪句不合适，直接说改哪儿。"

    # 模型这次只想聊天、坚持不给草案，但用户明明在说「想改点啥」——
    # 那就用规则补一张能点的草案。气泡宁可给一张朴素但可用的卡，
    # 也不要回一堆好听的、然后什么也定不下来。
    if (not isinstance(draft, dict) and not dropped
            and _wants_a_goal(last_user)):
        from app.api.goal import _rule_draft
        draft = _rule_draft(last_user, "你")
        if not say:
            say = "我把它压成了这样，你看看合不合适。"

    out: dict = {
        "say": say or "我在。想聊什么，或者想改哪件事？",
        "draft": None,
        "subject_name": _display_title(_subject_name(db, stype, sid, current_user.id)),
    }

    # 已经到上限，而用户还在要新目标：不管模型给没给草案，都得说清为什么给不了。
    # 否则他只会看到一句「我在，想聊什么」，像是没听见他说话。
    active_count = db.query(Goal).filter(
        Goal.subject_type == stype,
        Goal.subject_id == sid,
        Goal.status.in_(("active", "pending")),
    ).count()
    if active_count >= MAX_GOALS and _wants_a_goal(last_user):
        out["limited"] = True
        out["say"] = "手上已经有三个目标了，先结束一个，我再帮你加。"
        return out

    if isinstance(draft, dict):
        active = db.query(Goal).filter(
            Goal.subject_type == stype,
            Goal.subject_id == sid,
            Goal.status.in_(("active", "pending")),
        ).count()
        if active >= MAX_GOALS:
            out["limited"] = True
            out["say"] = "手上已经有三个目标了，先结束一个，我再帮你加。"
        else:
            normalized = _normalize_draft(draft, last_user, out["subject_name"])
            normalized["subject_type"] = stype
            normalized["subject_id"] = None if stype == "user" else sid
            # 给孩子的目标要孩子点头
            normalized["need_confirm"] = stype == "child"
            out["draft"] = normalized

    if result.get("fallback"):
        out["fallback"] = True
    return out


@router.get("/ping", response_model=dict)
async def ping():
    """配置自检：不写库，只回答「模型到底通不通」。

    以前 AI 配错了没人知道——接口照样 200，只是悄悄走规则兜底。
    """
    from app.core.config import settings
    from app.services.llm import chat as llm_chat

    info = {
        "configured": bool(settings.AI_API_KEY),
        "base_url": settings.AI_BASE_URL,
        "model": settings.AI_MODEL,
        "style": getattr(settings, "AI_API_STYLE", "auto"),
    }
    if not info["configured"]:
        return {**info, "ok": False, "error": "没有配置 AI_API_KEY，所有 AI 功能都在用规则兜底"}

    import time

    started = time.time()
    try:
        # 不给太小的 max_tokens：推理型模型会先把预算花在思维链上，正文就是空的
        text = await llm_chat(
            "回答要极短，不超过 6 个字。",
            "用一句话说明你现在能正常工作。",
            max_tokens=200,
            temperature=0,
        )
    except Exception as exc:  # noqa: BLE001 - 自检要把原因给出去
        return {**info, "ok": False, "error": str(exc)[:300]}
    return {
        **info,
        "ok": bool(text),
        "latency_ms": int((time.time() - started) * 1000),
        "reply": (text or "")[:40],
    }
