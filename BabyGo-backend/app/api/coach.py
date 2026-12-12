"""AI 教练：挂在账号上的陪伴层，不进关系表。

定位是三句话：
- 能聊天、能安排今天的事、能判定你有没有做到；
- 能发虚拟奖励（勋章、称号、连续天数），也能收回去；
- **不能发时间币**、不能撤销真人对你的约束。

最后一条是硬边界：币一旦能凭空印，它在真人关系里的约束力立刻归零。
单人用户的兑换额度由自己的专注产出，不由教练施舍。
"""
import json
from datetime import datetime, date, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.db.session import get_db
from app.middleware.auth import get_current_parent_user
from app.models.bond import CoachPlan, CoachRedemption
from app.models.child import ChildInfo
from app.models.tomato import TomatoFocusRecord

router = APIRouter(prefix="/api/coach", tags=["coach"])

# 冷静期：AI 批得比真人还严，这个设定才立得住
COOLING_HOURS = 24
# 完成一件教练安排的事，折算 25 分钟娱乐额度（不涉及时间币）
MINUTES_PER_PLAN = 25

_LEVELS = [
    (0, "见习"), (3, "入门"), (7, "稳定"), (21, "可靠"), (60, "硬核"),
]


class ChatRequest(BaseModel):
    message: str = Field(..., min_length=1, max_length=500)
    persona_id: Optional[int] = Field(default=None, comment="跟哪一位教练说")


class PlanCreate(BaseModel):
    title: str = Field(..., min_length=1, max_length=120)


class RedeemCreate(BaseModel):
    minutes: int = Field(gt=0, le=240)
    reward: Optional[str] = Field(default=None, max_length=120)


def _today() -> str:
    return date.today().isoformat()


def _focus_minutes_today(db: Session, user_id: int) -> int:
    """今日专注分钟：自己的番茄 + 自己名下孩子的番茄，不额外采集任何东西。

    通用主体之后，成年人自己开的专注也必须算进额度，否则自己练了却换不到，闭环断了。
    """
    child_ids = [c.id for c in db.query(ChildInfo).filter(
        ChildInfo.parent_id == user_id, ChildInfo.status == True  # noqa: E712
    ).all()]
    start = datetime.combine(date.today(), datetime.min.time())
    from sqlalchemy import or_
    mine = (TomatoFocusRecord.subject_type == "user") & (TomatoFocusRecord.subject_id == user_id)
    if child_ids:
        theirs = (TomatoFocusRecord.subject_type == "child") & \
                 (TomatoFocusRecord.subject_id.in_(child_ids))
        owner = or_(mine, theirs)
    else:
        owner = mine
    rows = db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.start_time >= start,
        TomatoFocusRecord.focus_status == 1,
        owner,
    ).all()
    total = 0
    for r in rows:
        end = r.real_end_time or r.plan_end_time
        if end and r.start_time:
            total += max(int((end - r.start_time).total_seconds() // 60), 0)
    return total


def _streak(db: Session, user_id: int) -> int:
    """连续天数：今天或昨天有完成的事，就往前数。断了就归零——勋章是可以被收回的。"""
    rows = db.query(CoachPlan).filter(
        CoachPlan.user_id == user_id, CoachPlan.done == True  # noqa: E712
    ).all()
    days = {r.day for r in rows}
    if not days:
        return 0
    cursor = date.today()
    if cursor.isoformat() not in days:
        cursor = cursor - timedelta(days=1)
        if cursor.isoformat() not in days:
            return 0
    streak = 0
    while cursor.isoformat() in days:
        streak += 1
        cursor = cursor - timedelta(days=1)
    return streak


def _level(streak: int) -> tuple:
    title = _LEVELS[0][1]
    level = 1
    for idx, (need, name) in enumerate(_LEVELS):
        if streak >= need:
            level = idx + 1
            title = name
    return level, title


def _badges(streak: int, done_total: int, focus_minutes: int) -> list:
    out = []
    if streak >= 3:
        out.append({"code": "streak3", "title": "连着三天", "icon": "flame"})
    if streak >= 7:
        out.append({"code": "streak7", "title": "一整周", "icon": "calendar"})
    if done_total >= 10:
        out.append({"code": "done10", "title": "做了十件事", "icon": "check"})
    if focus_minutes >= 60:
        out.append({"code": "focus60", "title": "专注一小时", "icon": "timer"})
    return out


@router.get("/profile", response_model=dict)
def profile(current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """教练看到的你：连续天数、今天做到几件、今天攒了多少额度。"""
    plan_rows = db.query(CoachPlan).filter(CoachPlan.user_id == current_user.id).all()
    today_plans = [p for p in plan_rows if p.day == _today()]
    done_total = len([p for p in plan_rows if p.done])
    streak = _streak(db, current_user.id)
    level, title = _level(streak)
    focus = _focus_minutes_today(db, current_user.id)

    done_today = len([p for p in today_plans if p.done])
    earned = focus + done_today * MINUTES_PER_PLAN

    used = db.query(func.coalesce(func.sum(CoachRedemption.minutes), 0)).filter(
        CoachRedemption.user_id == current_user.id,
        CoachRedemption.status == "approved",
        func.date(CoachRedemption.decided_at) == date.today(),
    ).scalar() or 0

    pending = db.query(CoachRedemption).filter(
        CoachRedemption.user_id == current_user.id,
        CoachRedemption.status == "cooling",
    ).order_by(CoachRedemption.created_at.desc()).first()

    return {
        "level": level,
        "title": title,
        "streak_days": streak,
        "badges": _badges(streak, done_total, focus),
        "today": {
            "date": _today(),
            "plans": [
                {"id": p.id, "title": p.title, "done": bool(p.done)} for p in today_plans
            ],
            "done_count": done_today,
            "focus_minutes": focus,
        },
        "quota": {
            "earned_minutes": earned,
            "used_minutes": int(used),
            "available_minutes": max(earned - int(used), 0),
        },
        "cooling": {
            "id": pending.id,
            "minutes": pending.minutes,
            "reward": pending.reward,
            "until": pending.cooling_until.isoformat(),
        } if pending else None,
    }


@router.post("/plan", response_model=dict)
def add_plan(
    data: PlanCreate,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """安排今天的一件事。教练不做长期任务系统，只让今天有具体的事。"""
    count = db.query(CoachPlan).filter(
        CoachPlan.user_id == current_user.id, CoachPlan.day == _today()
    ).count()
    if count >= 5:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="今天已经安排了 5 件，先做完再说")
    row = CoachPlan(user_id=current_user.id, day=_today(), title=data.title.strip())
    db.add(row)
    db.commit()
    db.refresh(row)
    return {"id": row.id, "title": row.title, "done": False}


@router.post("/plan/{plan_id}/done", response_model=dict)
def finish_plan(
    plan_id: int,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    row = db.query(CoachPlan).filter(
        CoachPlan.id == plan_id, CoachPlan.user_id == current_user.id
    ).first()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有这件事")
    row.done = not row.done
    db.commit()
    return {"id": row.id, "done": bool(row.done)}


@router.post("/chat", response_model=dict)
async def chat(
    data: ChatRequest,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """和教练说话。有模型就用模型，没有就按规则回——绝不能因为没配模型就不能用。"""
    info = profile(current_user=current_user, db=db)
    text = data.message.strip()

    # 指定教练时，把它的风格和目标带进上下文，让它「像那个人」在说话
    persona = None
    goal_titles = []
    if data.persona_id:
        from app.models.bond import CoachPersona, CoachGoal
        persona = db.query(CoachPersona).filter(
            CoachPersona.id == data.persona_id, CoachPersona.user_id == current_user.id
        ).first()
        if persona:
            goal_titles = [g.title for g in db.query(CoachGoal).filter(
                CoachGoal.persona_id == persona.id, CoachGoal.status == "active"
            ).all()]
            info["persona"] = {
                "id": persona.id, "name": persona.name, "style": persona.style,
                "focus": persona.focus, "goals": goal_titles,
            }

    context = (
        f"用户连续 {info['streak_days']} 天，"
        f"今天安排了 {len(info['today']['plans'])} 件事、完成 {info['today']['done_count']} 件，"
        f"今日专注 {info['today']['focus_minutes']} 分钟，"
        f"可用娱乐额度 {info['quota']['available_minutes']} 分钟。"
    )
    if info.get("persona"):
        p = info["persona"]
        context += (
            f" 你现在扮演用户指定的教练「{p['name']}」，风格 {p['style']}，"
            f"关注领域 {p['focus'] or '不限'}，已定的目标：{'、'.join(p['goals']) or '还没定'}。"
            "先复述你听到的目标，再追问一个让它变具体的问题；不要一次给一长串。"
        )

    reply = None
    try:
        from app.api.assistant import _call_llm

        reply = await _call_llm(
            "你是一个自律教练，不是聊天机器人。说话短、具体、不哄人，"
            "每次只推进一步：要么给一个可执行的小任务，要么追问一句。"
            "你不能发放时间币，也不要承诺任何奖励。\n" + context,
            text,
        )
    except Exception:
        reply = None

    if not reply:
        reply = _rule_reply(text, info)

    return {"reply": reply, "profile": info}


def _rule_reply(text: str, info: dict) -> str:
    """没有模型时的兜底：不假装聪明，给一句能用的话。"""
    if any(k in text for k in ("不想", "没用", "算了", "放弃")):
        return "那就把今天缩到最小：挑一件五分钟能做完的，做完就算今天过了。"
    if any(k in text for k in ("奖励", "兑换", "玩")):
        left = info["quota"]["available_minutes"]
        return f"你现在有 {left} 分钟额度。想换就说换多少，但要等 24 小时才生效。"
    if info["today"]["done_count"] == 0 and not info["today"]["plans"]:
        return "今天还没安排事。挑一件今天必须做完的，我记下来。"
    if info["today"]["done_count"] < len(info["today"]["plans"]):
        return f"还剩 {len(info['today']['plans']) - info['today']['done_count']} 件没做，先做最小那件。"
    return f"今天的事做完了，连续第 {info['streak_days']} 天。要不要给明天留一件？"


@router.post("/redeem", response_model=dict)
def request_redeem(
    data: RedeemCreate,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """申请兑换娱乐时长。教练会批，但要等 24 小时——这一刻就是约束本身。"""
    info = profile(current_user=current_user, db=db)
    if data.minutes > info["quota"]["available_minutes"]:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"额度不够，你现在只有 {info['quota']['available_minutes']} 分钟",
        )
    if info["cooling"]:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="上一个申请还在冷静期里")
    row = CoachRedemption(
        user_id=current_user.id, minutes=data.minutes, reward=data.reward,
        status="cooling", cooling_until=datetime.now() + timedelta(hours=COOLING_HOURS),
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return {
        "id": row.id, "status": row.status, "minutes": row.minutes,
        "cooling_until": row.cooling_until.isoformat(),
        "message": f"{COOLING_HOURS} 小时后跟我说一声，我再批。这期间你要是改主意，随时能撤。",
    }


@router.post("/redeem/{redeem_id}/confirm", response_model=dict)
def confirm_redeem(
    redeem_id: int,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    row = db.query(CoachRedemption).filter(
        CoachRedemption.id == redeem_id, CoachRedemption.user_id == current_user.id
    ).first()
    if not row or row.status != "cooling":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有待确认的申请")
    if row.cooling_until > datetime.now():
        left = int((row.cooling_until - datetime.now()).total_seconds() // 60)
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"冷静期还剩 {left} 分钟")
    row.status = "approved"
    row.decided_at = datetime.now()
    db.commit()
    return {"id": row.id, "status": row.status, "minutes": row.minutes}


@router.delete("/redeem/{redeem_id}", response_model=dict)
def cancel_redeem(
    redeem_id: int,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    row = db.query(CoachRedemption).filter(
        CoachRedemption.id == redeem_id, CoachRedemption.user_id == current_user.id
    ).first()
    if not row or row.status != "cooling":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有待确认的申请")
    row.status = "cancelled"
    row.decided_at = datetime.now()
    db.commit()
    return {"ok": True}
