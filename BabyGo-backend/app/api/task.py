from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.schemas.task import TaskConfigCreate, TaskConfigUpdate, TaskConfigResponse, DailyCheckRecordCreate, DailyCheckRecordResponse
from app.schemas.check_config import CheckRewardConfigCreate, CheckRewardConfigUpdate, CheckRewardConfigResponse
from app.crud.task import (
    create_task, get_tasks_by_parent, get_tasks_by_child, get_task_by_id, update_task, delete_task,
    create_check_record, get_check_records_by_child,
    get_check_reward_configs_by_parent, create_check_reward_config,
    update_check_reward_config, delete_check_reward_config
)
from app.models.task import DailyCheckRecord
from app.crud.child import get_child_by_id
from app.crud.reward import create_score_flow, update_child_score
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/task", tags=["task"])

@router.post("", response_model=TaskConfigResponse)
def create_task_config(task: TaskConfigCreate, current_user = Depends(require_parent_session), 
                       db: Session = Depends(get_db)):
    return create_task(db, current_user.id, task)

@router.get("", response_model=list[TaskConfigResponse])
def list_tasks(child_id: int = None, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    if child_id:
        child = get_child_by_id(db, child_id)
        if not child or child.parent_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
        return get_tasks_by_child(db, child_id)
    return get_tasks_by_parent(db, current_user.id)

@router.get("/{task_id}", response_model=TaskConfigResponse)
def get_task(task_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    task = get_task_by_id(db, task_id)
    if not task or task.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="任务不存在")
    return task

@router.put("/{task_id}", response_model=TaskConfigResponse)
def update_task_config(task_id: int, task: TaskConfigUpdate, current_user = Depends(require_parent_session), 
                       db: Session = Depends(get_db)):
    updated_task = update_task(db, task_id, current_user.id, task)
    if not updated_task:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="任务不存在")
    return updated_task

@router.delete("/{task_id}", response_model=dict)
def delete_task_config(task_id: int, current_user = Depends(require_parent_session), 
                       db: Session = Depends(get_db)):
    success = delete_task(db, task_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="任务不存在")
    return {"message": "删除成功"}

@router.post("/check", response_model=DailyCheckRecordResponse)
def create_check(check_record: DailyCheckRecordCreate, current_user = Depends(get_current_parent_user),
                 db: Session = Depends(get_db)):
    child = get_child_by_id(db, check_record.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")

    # 家长规则：类型是否开启 + 每日上限
    from app.crud.habit import validate_check_allowed, get_or_create_habit, habit_to_dict
    validate_check_allowed(db, check_record.child_id, current_user.id, check_record.check_type)

    score_change = 0.0
    if check_record.task_id:
        task = get_task_by_id(db, check_record.task_id)
        if task and task.parent_id == current_user.id:
            score_change = float(task.reward_score)
    else:
        # 没有关联任务时，从打卡奖励配置中获取默认积分
        from app.crud.task import get_check_reward_config
        config = get_check_reward_config(db, current_user.id, check_record.check_type)
        if config:
            score_change = float(config.reward_score)

    habit = habit_to_dict(get_or_create_habit(db, check_record.child_id, current_user.id))
    require_review = bool(habit.get("require_review"))

    if require_review and score_change > 0:
        # 待审：先记 pending_score，不发星
        record = create_check_record(
            db, check_record,
            score_change=0.0,
            review_status=1,
            pending_score=score_change,
        )
        return record

    # 即时发星
    balance_before = float(child.available_score)
    record = create_check_record(db, check_record, score_change, review_status=0, pending_score=0)

    if score_change > 0:
        update_child_score(db, check_record.child_id, score_change)
        create_score_flow(db, check_record.child_id, balance_before, score_change,
                          "reward", "check", record.id, f"打卡奖励积分({check_record.check_type})")

    return record

@router.get("/check/list", response_model=list[DailyCheckRecordResponse])
def list_check_records(child_id: int, page: int = 1, page_size: int = 20,
                       current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return get_check_records_by_child(db, child_id, page, page_size)


@router.get("/check/today-stats")
def get_today_check_stats(child_id: int, current_user = Depends(get_current_parent_user),
                          db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    
    from datetime import datetime, timedelta
    from sqlalchemy import func
    
    today_start = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    today_end = today_start + timedelta(days=1)
    
    today_count = db.query(func.count(DailyCheckRecord.id)).filter(
        DailyCheckRecord.child_id == child_id,
        DailyCheckRecord.check_time >= today_start,
        DailyCheckRecord.check_time < today_end
    ).scalar()
    
    consecutive_days = 0
    check_date = today_start.date()
    while True:
        day_start = datetime.combine(check_date, datetime.min.time())
        day_end = day_start + timedelta(days=1)
        has_record = db.query(DailyCheckRecord.id).filter(
            DailyCheckRecord.child_id == child_id,
            DailyCheckRecord.check_time >= day_start,
            DailyCheckRecord.check_time < day_end
        ).first()
        
        if has_record:
            consecutive_days += 1
            check_date -= timedelta(days=1)
        else:
            break
    
    return {
        "today_count": today_count,
        "consecutive_days": consecutive_days
    }


@router.get("/check/week-stats")
def get_week_check_stats(child_id: int, current_user=Depends(get_current_parent_user),
                         db: Session = Depends(get_db)):
    """近 7 天打卡趋势（家长端统计图）"""
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")

    from datetime import datetime, timedelta
    from sqlalchemy import func

    today = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    week_ago = today - timedelta(days=6)
    rows = (
        db.query(func.date(DailyCheckRecord.check_time), func.count(DailyCheckRecord.id))
        .filter(
            DailyCheckRecord.child_id == child_id,
            DailyCheckRecord.check_time >= week_ago,
        )
        .group_by(func.date(DailyCheckRecord.check_time))
        .all()
    )
    by_day = {str(d): int(c) for d, c in rows}
    labels, values = [], []
    for i in range(7):
        day = week_ago + timedelta(days=i)
        key = day.strftime("%Y-%m-%d")
        labels.append(["一", "二", "三", "四", "五", "六", "日"][day.weekday()])
        values.append(by_day.get(key, 0))
    return {"labels": labels, "values": values, "total": sum(values)}


# ============ 打卡奖励配置 API ============

@router.get("/check/reward-config", response_model=list[CheckRewardConfigResponse])
def list_check_reward_configs(current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """获取家长的打卡奖励配置列表（首次访问自动初始化默认配置）"""
    return get_check_reward_configs_by_parent(db, current_user.id)


@router.post("/check/reward-config", response_model=CheckRewardConfigResponse)
def create_check_reward(config: CheckRewardConfigCreate, current_user = Depends(require_parent_session),
                        db: Session = Depends(get_db)):
    """为指定打卡类型创建/更新奖励配置"""
    return create_check_reward_config(db, current_user.id, config)


@router.put("/check/reward-config/{config_id}", response_model=CheckRewardConfigResponse)
def update_check_reward(config_id: int, config: CheckRewardConfigUpdate,
                        current_user = Depends(require_parent_session), db: Session = Depends(get_db)):
    updated = update_check_reward_config(db, config_id, current_user.id, config)
    if not updated:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="配置不存在")
    return updated


@router.delete("/check/reward-config/{config_id}", response_model=dict)
def delete_check_reward(config_id: int, current_user = Depends(require_parent_session),
                        db: Session = Depends(get_db)):
    success = delete_check_reward_config(db, config_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="配置不存在")
    return {"message": "删除成功"}
