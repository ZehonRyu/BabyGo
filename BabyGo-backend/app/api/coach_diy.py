"""DIY 教练：一个人可以有几个教练，每个教练有自己的风格和目标。

边界和 coach.py 一样：不发时间币、不撤销真人的约束。
这里多做两件事：定风格、把对话里的话落成具体目标。
"""
import json
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.db.session import get_db
from app.middleware.auth import get_current_parent_user
from app.models.bond import CoachPersona, CoachGoal, CoachPlan

router = APIRouter(prefix="/api/coach", tags=["coach-diy"])

STYLES = ("steady", "strict", "gentle")


class PersonaCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=40)
    style: str = Field(default="steady", max_length=20)
    focus: Optional[str] = Field(default=None, max_length=80)
    avatar: str = Field(default="coach", max_length=20)
    nudge_in_app: bool = True
    nudge_push: bool = False
    nudge_voice: bool = False
    nudge_photo: bool = False
    nudge_location: bool = False
    nudge_streak: bool = True


class PersonaUpdate(BaseModel):
    name: Optional[str] = Field(default=None, max_length=40)
    style: Optional[str] = Field(default=None, max_length=20)
    focus: Optional[str] = Field(default=None, max_length=80)
    avatar: Optional[str] = Field(default=None, max_length=20)
    nudge_in_app: Optional[bool] = None
    nudge_push: Optional[bool] = None
    nudge_voice: Optional[bool] = None
    nudge_photo: Optional[bool] = None
    nudge_location: Optional[bool] = None
    nudge_streak: Optional[bool] = None


class GoalCreate(BaseModel):
    title: str = Field(..., min_length=1, max_length=120)
    criteria: Optional[str] = Field(default=None, max_length=300)


class GoalUpdate(BaseModel):
    title: Optional[str] = Field(default=None, max_length=120)
    criteria: Optional[str] = Field(default=None, max_length=300)
    status: Optional[str] = Field(default=None, max_length=20)


class PlanCreate(BaseModel):
    title: str = Field(..., min_length=1, max_length=120)


def _persona_dict(p: CoachPersona, goal_count: int = 0, done_count: int = 0) -> dict:
    return {
        "id": p.id,
        "name": p.name,
        "style": p.style,
        "focus": p.focus,
        "avatar": p.avatar,
        "nudge": {
            "in_app": bool(p.nudge_in_app),
            "push": bool(p.nudge_push),
            "voice": bool(p.nudge_voice),
            "photo": bool(p.nudge_photo),
            "location": bool(p.nudge_location),
            "streak": bool(p.nudge_streak),
        },
        "goal_count": goal_count,
        "done_count": done_count,
    }


def _goal_dict(g: CoachGoal) -> dict:
    return {
        "id": g.id,
        "persona_id": g.persona_id,
        "title": g.title,
        "criteria": g.criteria,
        "status": g.status,
        "created_at": g.created_at.isoformat() if g.created_at else None,
    }


def _get_persona(db: Session, user_id: int, persona_id: int) -> CoachPersona:
    p = db.query(CoachPersona).filter(
        CoachPersona.id == persona_id, CoachPersona.user_id == user_id
    ).first()
    if not p:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有这个教练")
    return p


@router.get("/personas", response_model=list)
def list_personas(current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    rows = db.query(CoachPersona).filter(
        CoachPersona.user_id == current_user.id
    ).order_by(CoachPersona.id).all()
    if not rows:
        # 第一次进来先给一个默认教练，不用用户先 DIY
        db.add(CoachPersona(user_id=current_user.id, name="小陪练", style="steady"))
        db.commit()
        rows = db.query(CoachPersona).filter(
            CoachPersona.user_id == current_user.id
        ).order_by(CoachPersona.id).all()
    out = []
    for p in rows:
        goals = db.query(CoachGoal).filter(
            CoachGoal.persona_id == p.id, CoachGoal.status == "active"
        ).count()
        done = db.query(func.count(CoachPlan.id)).filter(
            CoachPlan.persona_id == p.id, CoachPlan.done == True  # noqa: E712
        ).scalar() or 0
        out.append(_persona_dict(p, goals, int(done)))
    return out


@router.post("/personas", response_model=dict)
def create_persona(data: PersonaCreate, current_user=Depends(get_current_parent_user),
                   db: Session = Depends(get_db)):
    count = db.query(func.count(CoachPersona.id)).filter(
        CoachPersona.user_id == current_user.id
    ).scalar() or 0
    if count >= 12:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="教练最多 12 位，先删掉不用的")
    style = data.style if data.style in STYLES else "steady"
    p = CoachPersona(
        user_id=current_user.id, name=data.name.strip(), style=style,
        focus=(data.focus or "").strip() or None, avatar=data.avatar,
        nudge_in_app=data.nudge_in_app, nudge_push=data.nudge_push,
        nudge_voice=data.nudge_voice, nudge_photo=data.nudge_photo,
        nudge_location=data.nudge_location, nudge_streak=data.nudge_streak,
    )
    db.add(p)
    db.commit()
    db.refresh(p)
    return _persona_dict(p)


@router.put("/personas/{persona_id}", response_model=dict)
def update_persona(persona_id: int, data: PersonaUpdate,
                   current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    p = _get_persona(db, current_user.id, persona_id)
    for field in ("name", "style", "focus", "avatar", "nudge_in_app", "nudge_push",
                  "nudge_voice", "nudge_photo", "nudge_location", "nudge_streak"):
        value = getattr(data, field)
        if value is not None:
            if field == "style" and value not in STYLES:
                continue
            setattr(p, field, value.strip() if isinstance(value, str) else value)
    db.commit()
    db.refresh(p)
    return _persona_dict(p)


@router.delete("/personas/{persona_id}", response_model=dict)
def delete_persona(persona_id: int, current_user=Depends(get_current_parent_user),
                   db: Session = Depends(get_db)):
    p = _get_persona(db, current_user.id, persona_id)
    # 不许删到一个都不剩：至少留一个教练
    count = db.query(func.count(CoachPersona.id)).filter(
        CoachPersona.user_id == current_user.id
    ).scalar() or 0
    if count <= 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="至少留一个教练")
    db.delete(p)
    db.commit()
    return {"ok": True}


@router.get("/personas/{persona_id}/goals", response_model=list)
def list_goals(persona_id: int, current_user=Depends(get_current_parent_user),
               db: Session = Depends(get_db)):
    _get_persona(db, current_user.id, persona_id)
    rows = db.query(CoachGoal).filter(
        CoachGoal.persona_id == persona_id, CoachGoal.user_id == current_user.id
    ).order_by(CoachGoal.id.desc()).all()
    return [_goal_dict(g) for g in rows]


@router.post("/personas/{persona_id}/goals", response_model=dict)
def create_goal(persona_id: int, data: GoalCreate,
                current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    _get_persona(db, current_user.id, persona_id)
    g = CoachGoal(
        persona_id=persona_id, user_id=current_user.id,
        title=data.title.strip(), criteria=(data.criteria or "").strip() or None,
    )
    db.add(g)
    db.commit()
    db.refresh(g)
    return _goal_dict(g)


@router.put("/goals/{goal_id}", response_model=dict)
def update_goal(goal_id: int, data: GoalUpdate,
                current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    g = db.query(CoachGoal).filter(
        CoachGoal.id == goal_id, CoachGoal.user_id == current_user.id
    ).first()
    if not g:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有这个目标")
    for field in ("title", "criteria", "status"):
        value = getattr(data, field)
        if value is not None:
            setattr(g, field, value.strip() if isinstance(value, str) else value)
    db.commit()
    db.refresh(g)
    return _goal_dict(g)


@router.post("/personas/{persona_id}/plan", response_model=dict)
def add_plan(persona_id: int, data: PlanCreate,
             current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """某位教练安排今天的一件事。"""
    _get_persona(db, current_user.id, persona_id)
    from datetime import date
    count = db.query(func.count(CoachPlan.id)).filter(
        CoachPlan.user_id == current_user.id,
        CoachPlan.persona_id == persona_id,
        CoachPlan.day == date.today().isoformat(),
    ).scalar() or 0
    if count >= 5:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="这位教练今天已经安排了 5 件")
    row = CoachPlan(user_id=current_user.id, persona_id=persona_id,
                    day=date.today().isoformat(), title=data.title.strip())
    db.add(row)
    db.commit()
    db.refresh(row)
    return {"id": row.id, "title": row.title, "done": False, "persona_id": persona_id}


@router.get("/personas/{persona_id}/nudge", response_model=dict)
def nudge_status(persona_id: int, current_user=Depends(get_current_parent_user),
                 db: Session = Depends(get_db)):
    """督促面板：只给事实——今天安排了几件、做了几件、断了几天。
    系统分不出用户是没做还是没看到通知，所以不写「督促成功几次」。
    """
    from datetime import date, timedelta
    p = _get_persona(db, current_user.id, persona_id)
    today = date.today().isoformat()
    plans = db.query(CoachPlan).filter(
        CoachPlan.persona_id == persona_id, CoachPlan.user_id == current_user.id
    ).all()
    today_plans = [r for r in plans if r.day == today]
    done_days = {r.day for r in plans if r.done}
    streak = 0
    cursor = date.today()
    if cursor.isoformat() not in done_days:
        cursor -= timedelta(days=1)
    while cursor.isoformat() in done_days:
        streak += 1
        cursor -= timedelta(days=1)
    return {
        "persona_id": persona_id,
        "nudge": _persona_dict(p)["nudge"],
        "today": {
            "planned": len(today_plans),
            "done": len([r for r in today_plans if r.done]),
        },
        "streak_days": streak,
        "needs_nudge": len(today_plans) == 0 or any(not r.done for r in today_plans),
    }
