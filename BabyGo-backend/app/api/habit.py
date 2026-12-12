from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, get_current_admin_user, require_parent_session
from app.crud.child import get_child_by_id
from app.crud import habit as habit_crud
from app.schemas.habit import HabitSettingUpdate, SystemConfigUpdate
from app.models.reward import RewardConfig

router = APIRouter(prefix="/api/habit", tags=["habit"])


@router.get("/child/{child_id}")
def get_child_habit(child_id: int, current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    row = habit_crud.get_or_create_habit(db, child_id, current_user.id)
    return habit_crud.habit_to_dict(row)


@router.put("/child/{child_id}")
def update_child_habit(
    child_id: int,
    data: HabitSettingUpdate,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    row = habit_crud.update_habit(db, child_id, current_user.id, data)
    return habit_crud.habit_to_dict(row)


@router.get("/child/{child_id}/today-plan")
def get_today_plan(child_id: int, current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """儿童今日打卡计划（家长监督 / 儿童首页共用）"""
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    plan = habit_crud.build_today_plan(db, child_id, current_user.id)

    # 最近可兑换奖励（给孩子看进度）
    rewards = (
        db.query(RewardConfig)
        .filter(RewardConfig.parent_id == current_user.id, RewardConfig.is_active == True)
        .order_by(RewardConfig.required_score.asc())
        .all()
    )
    score = float(child.available_score or 0)
    next_reward = None
    for r in rewards:
        need = float(r.required_score or 0)
        if need > score:
            next_reward = {
                "id": r.id,
                "name": r.reward_name,
                "required_score": need,
                "current_score": score,
                "remain": max(0, need - score),
                "progress": min(1.0, score / need) if need > 0 else 1.0,
            }
            break
    if next_reward is None and rewards:
        r = rewards[-1]
        need = float(r.required_score or 0)
        next_reward = {
            "id": r.id,
            "name": r.reward_name,
            "required_score": need,
            "current_score": score,
            "remain": 0,
            "progress": 1.0,
            "reachable": True,
        }

    plan["child_name"] = child.name
    plan["available_score"] = score
    plan["next_reward"] = next_reward
    return plan


# ---- admin system config ----
admin_router = APIRouter(prefix="/api/admin", tags=["admin"])


@admin_router.get("/system-config")
def list_system_config(current_user=Depends(get_current_admin_user), db: Session = Depends(get_db)):
    rows = habit_crud.get_system_configs(db)
    return [
        {"key": r.key, "value": r.value, "description": r.description, "updated_at": r.updated_at}
        for r in rows
    ]


@admin_router.put("/system-config")
def update_system_config(
    data: SystemConfigUpdate,
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    rows = habit_crud.upsert_system_configs(db, data.items)
    return [
        {"key": r.key, "value": r.value, "description": r.description, "updated_at": r.updated_at}
        for r in rows
    ]
