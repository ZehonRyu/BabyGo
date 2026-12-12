"""目标接口：对话出草案 → 确认才落库 → 进度回读。

设计上只有一条原则：**模型只提案，写库这一步永远由人点。**
所以 draft 不落库，commit 才写；confirm 决定它能不能生效。
"""
import json
import re
from datetime import datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.middleware.auth import (
    get_current_parent_user,
    get_request_child_id,
    get_request_role,
    require_parent_session,
)
from app.models.goal import Goal
from app.models.task import DailyCheckRecord, TaskConfig
from app.utils.subject import resolve_subject

router = APIRouter(prefix="/api/goal", tags=["goal"])

MAX_GOALS = 3  # 同时进行的目标上限：AI 会热情地给你设八个，必须有人拦
KINDS = ("check", "focus")

_DRAFT_SYSTEM = """你是「小成长星」里的目标教练。用户会说一句很模糊的想法，
你的任务不是鼓励，而是把它压成一个**今天就能验证**的目标。

规则（必须遵守）：
1. 一次最多问一个问题。若信息已经够，直接出草案，不要多问。
2. 最多问三句；第 3 轮必须给草案，哪怕信息不全（用保守的默认值）。
3. 草案必须包含「今天就能做完的一件小事」（first_step），具体到动作和数量。
4. 目标要小到丢人：宁可「每天 10 分钟」也不要「每天 1 小时」。
5. 不生成惩罚类目标（罚站、扣星、没收东西）；奖励只能是星星，0 到 50。
6. why 写「为什么做」，是给孩子/自己看的一句话，不是命令，不要出现「必须」「禁止」。
7. 用户说的是「少做某件事」时，不要定成「少玩 10 分钟」——那没法验证。
   换成一件能做到的正向动作：不是「少玩手机」，而是「放下手机之后去做的那 20 分钟」。

只输出 JSON，不要解释：
{"action":"ask","reply":"一句人话","question":"要追问的那一句"}
或
{"action":"draft","reply":"一句人话","draft":{
  "title":"12 字内的目标名","why":"一句话为什么",
  "kind":"check","daily_target":1,"unit":"次","times_per_week":7,
  "period_days":7,"reward_score":5,"first_step":"今天做的具体一件小事"}}"""


class DraftRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=500)
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    persona_id: Optional[int] = None
    round: int = 1
    history: Optional[list[str]] = None
    # 已经有一张草案时再说话：带着它改，不要从零再问一遍
    current: Optional[dict] = None


class DraftCommit(BaseModel):
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    title: str = Field(..., min_length=1, max_length=120)
    why: Optional[str] = Field(default=None, max_length=200)
    kind: str = "check"
    daily_target: int = 1
    unit: str = "次"
    times_per_week: int = 7
    period_days: int = 7
    reward_score: int = 0
    first_step: Optional[str] = Field(default=None, max_length=100)
    persona_id: Optional[int] = None
    # 监督者授权 AI 对证据打卡自动发星；默认关
    ai_auto_reward: bool = False


def _clamp(value, low: int, high: int, default: int) -> int:
    try:
        n = int(value)
    except (TypeError, ValueError):
        n = default
    return max(low, min(high, n))


def _subject_name(db: Session, subject_type: str, subject_id: int, user_id: int) -> str:
    if subject_type == "child":
        from app.crud.child import get_child_by_id

        child = get_child_by_id(db, subject_id)
        return child.name if child else "孩子"
    if subject_id == user_id:
        return "你"
    return "他"


def _display_title(subject_name: str) -> str:
    return "我自己" if subject_name == "你" else subject_name


def _standard_text(daily_target: int, unit: str, times_per_week: int) -> str:
    amount = f"{daily_target} {unit}"
    if times_per_week >= 7:
        return f"每天 {amount}"
    return f"每周 {times_per_week} 次，每次 {amount}"


_CN_DIGITS = {"一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
              "五": 5, "六": 6, "七": 7, "八": 8, "九": 9}


def _cn_to_int(raw: str) -> int:
    """「三页」「二十页」都要认。只认到 99，够用了。"""
    if raw.isdigit():
        return int(raw)
    if raw == "十":
        return 10
    if "十" in raw:
        head, _, tail = raw.partition("十")
        return _CN_DIGITS.get(head, 1) * 10 + _CN_DIGITS.get(tail, 0)
    return _CN_DIGITS.get(raw, 0)


def _goal_dict(db: Session, g: Goal, today: Optional[datetime] = None) -> dict:
    today = today or datetime.now()
    tasks = db.query(TaskConfig).filter(TaskConfig.goal_id == g.id).all()
    task_ids = [t.id for t in tasks]
    done_today = 0
    if task_ids:
        day_start = today.replace(hour=0, minute=0, second=0, microsecond=0)
        done_today = db.query(DailyCheckRecord).filter(
            DailyCheckRecord.task_id.in_(task_ids),
            DailyCheckRecord.check_time >= day_start,
            DailyCheckRecord.check_time < day_start + timedelta(days=1),
        ).count()
    days_left = None
    if g.end_at:
        days_left = max(0, (g.end_at.date() - today.date()).days + 1)
    return {
        "id": g.id,
        "subject_type": g.subject_type,
        "subject_id": g.subject_id,
        "title": g.title,
        "why": g.why,
        "kind": g.kind,
        "daily_target": g.daily_target,
        "unit": g.unit,
        "times_per_week": g.times_per_week,
        "period_days": g.period_days,
        "reward_score": g.reward_score,
        "status": g.status,
        "confirm_mode": g.confirm_mode,
        "ai_auto_reward": bool(g.ai_auto_reward),
        "standard": _standard_text(g.daily_target, g.unit, g.times_per_week),
        "first_step": tasks[0].task_name if tasks else None,
        "task_id": tasks[0].id if tasks else None,
        "done_today": done_today > 0,
        "days_left": days_left,
        "source": g.source,
        "created_at": g.created_at.isoformat() if g.created_at else None,
    }


def _active_goals(db: Session, subject_type: str, subject_id: int) -> list:
    return db.query(Goal).filter(
        Goal.subject_type == subject_type,
        Goal.subject_id == subject_id,
        Goal.status.in_(("active", "pending")),
    ).order_by(Goal.id.desc()).all()


def _rule_draft(text: str, subject_name: str) -> dict:
    """没有模型时的兜底：不假装聪明，但一定给得出一张能点的草案。"""
    minute = re.search(r"(\d+)\s*分钟", text)
    times = re.search(r"(\d+)\s*次", text)
    days = re.search(r"(\d+)\s*天", text)

    # 有「分钟」就按专注记，否则按一次打勾记
    kind = "focus" if minute else "check"
    unit = "分钟" if kind == "focus" else "次"
    daily_target = _clamp(minute.group(1), 5, 120, 20) if minute else _clamp(
        times.group(1) if times else 1, 1, 10, 1)

    title, why = f"每天 {daily_target}{unit}", "想让自己过得更踏实一点"
    patterns = [
        (("读", "书"), "每天读一点", "想让自己安静下来"),
        (("专注", "番茄"), "每天专注一会儿", "想把时间还给自己"),
        (("运动", "跑步", "锻炼"), "每天动一动", "想让身体好一点"),
        (("手机", "刷"), "少刷一会儿手机", "想把注意力拿回来"),
        (("作业", "写"), "每天先写完", "想少被催几次"),
        (("睡", "起床"), "按时睡觉", "想第二天不那么困"),
    ]
    for keys, t, w in patterns:
        if any(k in text for k in keys):
            title, why = t, w
            break
    else:
        if text.strip():
            # 兜底标题不要整句原话：去掉「想让/帮我/我要」这类开头，截断即可
            clean = re.sub(r"^(我想|我要|想要|想让|能不能|帮我|麻烦|让|给)", "", text.strip())
            title = clean.split("，")[0].split("。")[0][:12] or title

    first = (f"今天就做 {daily_target}{unit}" if kind == "focus"
             else "今天先做一次，做完就算")
    return {
        "title": title,
        "why": why,
        "kind": kind,
        "daily_target": daily_target,
        "unit": unit,
        "times_per_week": 7,
        "period_days": _clamp(days.group(1), 7, 90, 7) if days else 7,
        "reward_score": 5,
        "first_step": first,
    }


def _amount_from_text(text: str, target: int, unit: str):
    """从一句话里找「多少」。模型经常只写「每天半小时」，数字藏在中文里。

    按「时长 > 页/章/遍 > 个/组」的顺序认，认不出就原样返回。
    """
    if "半小时" in text:
        return 30, "分钟"
    half = re.search(r"([0-9]+|[一二两三四五六七八九十]+)\s*个?半?\s*小时", text)
    if half:
        n = _cn_to_int(half.group(1))
        if n > 0:
            return _clamp(n * 60 + (30 if "半" in half.group(0) else 0), 1, 240, 30), "分钟"
    minute = re.search(r"([0-9]+|[一二两三四五六七八九十]+)\s*分钟", text)
    if minute:
        n = _cn_to_int(minute.group(1))
        if n > 0:
            return _clamp(n, 1, 240, 10), "分钟"
    for pattern, u in (
        (r"([0-9]+|[一二两三四五六七八九十]+)\s*(页|章|遍|首|题)", None),
        (r"([0-9]+|[一二两三四五六七八九十]+)\s*(个|组|公里|次)", None),
    ):
        m = re.search(pattern, text)
        if m:
            n = _cn_to_int(m.group(1))
            if n > 0:
                return _clamp(n, 1, 240, target), m.group(2)
    return target, unit


def _normalize_draft(raw: dict, text: str, subject_name: str) -> dict:
    kind = str(raw.get("kind") or "check").strip().lower()
    if kind not in KINDS:
        kind = "check"
    fallback = _rule_draft(text, subject_name)
    title = str(raw.get("title") or "").strip()[:40] or fallback["title"]
    why = str(raw.get("why") or "").strip()[:120] or fallback["why"]
    unit = str(raw.get("unit") or "").strip()[:4] or ("分钟" if kind == "focus" else "次")
    target = _clamp(raw.get("daily_target"), 1, 240, fallback["daily_target"])
    # 标题里已经写了数量就以标题为准：用户看到的是「每天 2 页」，
    # 底下却存着「1 次」，两处对不上比不智能更糟。
    hit = re.search(r"([0-9]+|[一二两三四五六七八九十]+)\s*(页|章|分钟|个|遍|组|公里|次)", title)
    if hit:
        guess = _cn_to_int(hit.group(1))
        if guess > 0:
            target = _clamp(guess, 1, 240, target)
        unit = hit.group(2)
    elif unit == "次":
        # 「每天半小时」「读两页」这种量，模型经常只写进标题或原话里，
        # 别让它退化成「1 次」。标题认不出就回到用户原话里找——
        # 「睡前沙发翻书」这种标题根本没带数字，量只在他刚说的那句话里。
        target, unit = _amount_from_text(title, target, unit)
        if unit == "次" and text:
            target, unit = _amount_from_text(text, target, unit)
    # 标题写的是时长，就按专注记：打卡不会自己计时，专注才有分钟
    if unit == "分钟":
        kind = "focus"
    return {
        "title": title,
        "why": why,
        "kind": kind,
        "daily_target": target,
        "unit": unit,
        "times_per_week": _clamp(raw.get("times_per_week"), 1, 7, 7),
        "period_days": _clamp(raw.get("period_days"), 7, 90, 7),
        "reward_score": _clamp(raw.get("reward_score"), 0, 50, 5),
        "first_step": str(raw.get("first_step") or "").strip()[:60]
                      or fallback["first_step"],
    }


async def _ask_model(system: str, text: str) -> Optional[dict]:
    try:
        from app.api.assistant import _extract_json
        from app.services.llm import chat

        reply = await chat(system, text, max_tokens=800, temperature=0.3)
        return _extract_json(reply)
    except Exception:
        return None


@router.post("/draft", response_model=dict)
async def draft(data: DraftRequest, current_user=Depends(get_current_parent_user),
                db: Session = Depends(get_db)):
    """说一句话，拿一张草案。不写库。"""
    stype, sid = resolve_subject(db, current_user.id, data.subject_type, data.subject_id)
    name = _subject_name(db, stype, sid, current_user.id)
    active = _active_goals(db, stype, sid)

    context = (
        f"现在要为「{_display_title(name)}」定一个目标。\n"
        f"已经在进行的：{'、'.join(g.title for g in active) or '没有'}"
        f"（最多 {MAX_GOALS} 个，已经用了 {len(active)} 个）。\n"
        f"这是第 {max(1, data.round)} 轮对话。"
    )
    if data.history:
        context += "\n前面说过：" + " / ".join(data.history[-4:])
    if len(active) >= MAX_GOALS:
        context += "\n已经满了，先别新增，回复里提醒用户结束一个再来。"

    text = data.text.strip()
    if isinstance(data.current, dict) and data.current.get("title"):
        context += (
            "\n用户已经有一张草案：" + json.dumps(
                {k: data.current.get(k) for k in
                 ("title", "why", "kind", "daily_target", "unit", "period_days", "reward_score", "first_step")},
                ensure_ascii=False,
            )
            + "\n这次他说的是对草案的修改意见。直接出改好的草案，不要再追问，不要重头问一遍。"
        )
        data.round = 3  # 已经聊过一轮，别再问
    obj = await _ask_model(_DRAFT_SYSTEM, f"{context}\n\n用户说：{text}")

    if obj is not None:
        action = str(obj.get("action") or "").lower()
        if action == "ask" and data.round < 3 and len(active) < MAX_GOALS:
            question = str(obj.get("question") or "").strip()[:80]
            if question:
                return {
                    "mode": "question",
                    "reply": str(obj.get("reply") or "").strip()[:120],
                    "question": question,
                    "subject_name": _display_title(name),
                }
        if isinstance(obj.get("draft"), dict):
            draft = obj["draft"]
            if isinstance(data.current, dict):
                # 模型只改了标题没给别的字段时，别把原来的数量丢了
                for key in ("daily_target", "unit", "period_days", "reward_score", "first_step", "kind"):
                    if draft.get(key) in (None, "") and data.current.get(key) not in (None, ""):
                        draft[key] = data.current[key]
            return {
                "mode": "draft",
                "reply": str(obj.get("reply") or "").strip()[:120],
                "subject_name": _display_title(name),
                "draft": _normalize_draft(draft, text, name),
                "limited": len(active) >= MAX_GOALS,
            }

    # 模型不可用 / 输出不成形：用规则出的草案，保证这一步走得通
    return {
        "mode": "draft",
        "reply": "先按这个来，不合适我们再改。",
        "subject_name": _display_title(name),
        "draft": _normalize_draft({}, text, name),
        "limited": len(active) >= MAX_GOALS,
        "fallback": True,
    }


def _title_key(text: str) -> str:
    """标题压成骨架：去掉标点和空格，只留字和数字。

    「睡前半小时翻书」和「睡前半小时，翻书！」是同一件事，别让用户建两遍。
    """
    return "".join(ch for ch in (text or "") if ch.isalnum())


def _find_similar_goal(db: Session, stype: str, sid: int, title: str,
                       daily_target: int, unit: str):
    """已经有一个在做的、几乎一样的目标，就把它找出来。"""
    key = _title_key(title)
    if len(key) < 2:
        return None
    for g in _active_goals(db, stype, sid):
        other = _title_key(g.title)
        if not other:
            continue
        # 一个包含另一个，就算同一件事：用户改个措辞不该变成第二个目标
        if key == other or key in other or other in key:
            return g
    return None


@router.post("/commit", response_model=dict)
def commit(data: DraftCommit, current_user=Depends(require_parent_session),
           db: Session = Depends(get_db)):
    """用户点了「就按这个来」才写库。给孩子的先挂起，等孩子点头。"""
    stype, sid = resolve_subject(db, current_user.id, data.subject_type, data.subject_id)
    active = _active_goals(db, stype, sid)
    if len(active) >= MAX_GOALS:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"同时最多 {MAX_GOALS} 个目标，先结束一个再来",
        )

    twin = _find_similar_goal(db, stype, sid, data.title, data.daily_target, data.unit)
    if twin is not None:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"「{twin.title}」已经在做了，同一件事不用建两遍。想去掉就去目标里结束它。",
        )

    now = datetime.now()
    days = _clamp(data.period_days, 7, 90, 7)
    need_child = stype == "child"
    goal = Goal(
        owner_id=current_user.id,
        subject_type=stype,
        subject_id=sid,
        title=data.title.strip()[:120],
        why=(data.why or "").strip()[:200] or None,
        kind=data.kind if data.kind in KINDS else "check",
        daily_target=_clamp(data.daily_target, 1, 240, 1),
        unit=(data.unit or "次").strip()[:4],
        times_per_week=_clamp(data.times_per_week, 1, 7, 7),
        period_days=days,
        reward_score=_clamp(data.reward_score, 0, 50, 0),
        status="pending" if need_child else "active",
        confirm_mode="child" if need_child else "self",
        ai_auto_reward=bool(data.ai_auto_reward),
        start_at=now,
        # 今天就算第 1 天：7 天的期是「今天到第 7 天」，不是第 8 天
        end_at=now + timedelta(days=max(0, days - 1)),
        source="ai",
        persona_id=data.persona_id,
    )
    db.add(goal)
    db.flush()

    # 「今天那件事」落到 task_config，打卡、星星、统计都沿用老路径
    first_step = (data.first_step or "").strip()[:100] or goal.title
    db.add(TaskConfig(
        parent_id=current_user.id,
        child_id=sid if stype == "child" else None,
        subject_type=stype,
        subject_id=sid,
        goal_id=goal.id,
        task_name=first_step,
        task_type="check",
        cycle_type="daily",
        reward_score=goal.reward_score,
        description=goal.why,
        is_active=True,
    ))
    db.commit()
    db.refresh(goal)
    return _goal_dict(db, goal)


@router.get("/today", response_model=dict)
def today_goals(subject_type: Optional[str] = None, subject_id: Optional[int] = None,
                current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """首页要的那一条：今天还差什么。

    只返回正在生效的目标（pending 还没点头，不算数），最多三条，
    首页空间就这么点，多了等于没有。
    """
    stype, sid = resolve_subject(db, current_user.id, subject_type, subject_id)
    rows = db.query(Goal).filter(
        Goal.subject_type == stype,
        Goal.subject_id == sid,
        Goal.status == "active",
    ).order_by(Goal.id.asc()).limit(MAX_GOALS).all()
    now = datetime.now()
    items = []
    for g in rows:
        d = _goal_dict(db, g, now)
        if d["days_left"] is not None and d["days_left"] <= 0:
            # 到期了就不再往首页推，进度页里还看得到
            continue
        items.append(d)
    return {
        "subject_name": _display_title(_subject_name(db, stype, sid, current_user.id)),
        "items": items,
        "total": len(items),
        "done_today": sum(1 for i in items if i["done_today"]),
    }


@router.get("/list", response_model=dict)
def list_goals(subject_type: Optional[str] = None, subject_id: Optional[int] = None,
               current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    stype, sid = resolve_subject(db, current_user.id, subject_type, subject_id)
    rows = db.query(Goal).filter(
        Goal.subject_type == stype,
        Goal.subject_id == sid,
    ).order_by(Goal.id.desc()).all()
    return {
        "subject_name": _display_title(_subject_name(db, stype, sid, current_user.id)),
        "items": [_goal_dict(db, g) for g in rows],
        "max": MAX_GOALS,
    }


def _get_goal(db: Session, user_id: int, goal_id: int) -> Goal:
    goal = db.query(Goal).filter(Goal.id == goal_id).first()
    if not goal:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="目标不存在")
    if goal.owner_id != user_id and goal.subject_id != user_id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="目标不存在")
    return goal


@router.post("/{goal_id}/confirm", response_model=dict)
def confirm(goal_id: int, request: Request,
            current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """确认才生效。给孩子的目标只能孩子自己点，家长点了不算。"""
    goal = _get_goal(db, current_user.id, goal_id)
    if goal.status not in ("pending",):
        return _goal_dict(db, goal)

    role = get_request_role(request)
    if goal.subject_type == "child":
        kid_scope = get_request_child_id(request)
        if role != "kid" or kid_scope != goal.subject_id:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="这一步要孩子自己点确认",
            )

    goal.status = "active"
    goal.confirmed_at = datetime.now()
    db.commit()
    db.refresh(goal)
    return _goal_dict(db, goal)


@router.post("/{goal_id}/reject", response_model=dict)
def reject(goal_id: int, request: Request,
           current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """撤回 / 拒绝。这两种是不同的事，但落点一样：这条目标不生效。

    - 建的人（家长或本人）随时能撤回自己发的；
    - 孩子也能拒绝别人发给他的，这一步必须孩子自己点。
    """
    goal = _get_goal(db, current_user.id, goal_id)
    role = get_request_role(request)
    kid_scope = get_request_child_id(request)
    is_kid_of_this = goal.subject_type == "child" and role == "kid" and kid_scope == goal.subject_id
    if not is_kid_of_this and goal.owner_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有发起人才能撤回")
    goal.status = "rejected"
    for t in db.query(TaskConfig).filter(TaskConfig.goal_id == goal.id).all():
        t.is_active = False
    db.commit()
    return {"ok": True, "status": "rejected"}


@router.post("/{goal_id}/end", response_model=dict)
def end_goal(goal_id: int, current_user=Depends(require_parent_session),
             db: Session = Depends(get_db)):
    """结束不等于失败：账留着，只是不再催。"""
    goal = _get_goal(db, current_user.id, goal_id)
    goal.status = "done" if goal.status == "active" else "paused"
    for t in db.query(TaskConfig).filter(TaskConfig.goal_id == goal.id).all():
        t.is_active = False
    db.commit()
    return _goal_dict(db, goal)


@router.post("/{goal_id}/review", response_model=dict)
def review(goal_id: int, current_user=Depends(get_current_parent_user),
           db: Session = Depends(get_db)):
    """看进度，判断卡在哪一类：太难、太模糊、还是没时间。"""
    goal = _get_goal(db, current_user.id, goal_id)
    now = datetime.now()
    week_start = (now - timedelta(days=6)).replace(hour=0, minute=0, second=0, microsecond=0)
    task_ids = [t.id for t in db.query(TaskConfig).filter(TaskConfig.goal_id == goal.id).all()]

    dates = set()
    if task_ids:
        rows = db.query(DailyCheckRecord).filter(
            DailyCheckRecord.task_id.in_(task_ids),
            DailyCheckRecord.check_time >= week_start,
        ).all()
        dates = {r.check_time.date() for r in rows if r.check_time}

    week_target = goal.times_per_week
    week_done = min(len(dates), week_target)
    done_today = now.date() in dates
    days_left = max(0, (goal.end_at.date() - now.date()).days + 1) if goal.end_at else None

    if week_done >= week_target:
        advice = "这一周够了。别加量，稳住就是结果。"
    elif done_today:
        advice = "今天已经做到了，剩下的是别在今天加码。"
    elif week_target - week_done >= 3 and (now.weekday() >= 4):
        advice = "这周落下太多了。把标准降到一半，先把今天补上。"
    else:
        advice = "今天还差一次。挑最小的那一步做完就算。"

    return {
        "goal": _goal_dict(db, goal, now),
        "week_done": week_done,
        "week_target": week_target,
        "done_today": done_today,
        "days_left": days_left,
        "advice": advice,
    }
