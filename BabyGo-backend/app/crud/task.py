from sqlalchemy.orm import Session
from app.models.task import TaskConfig, DailyCheckRecord
from app.models.check_config import CheckRewardConfig
from app.schemas.task import TaskConfigCreate, TaskConfigUpdate, DailyCheckRecordCreate
from app.schemas.check_config import CheckRewardConfigCreate, CheckRewardConfigUpdate
from datetime import datetime
import json

def get_task_by_id(db: Session, task_id: int) -> TaskConfig:
    return db.query(TaskConfig).filter(TaskConfig.id == task_id).first()

def get_tasks_by_parent(db: Session, parent_id: int) -> list:
    return db.query(TaskConfig).filter(TaskConfig.parent_id == parent_id, TaskConfig.is_active == True).all()

def get_tasks_by_child(db: Session, child_id: int) -> list:
    from sqlalchemy import or_, and_
    return db.query(TaskConfig).filter(
        or_(
            and_(TaskConfig.subject_type == "child", TaskConfig.subject_id == child_id),
            TaskConfig.child_id == child_id,
            TaskConfig.child_id.is_(None),
        ),
        TaskConfig.is_active == True
    ).all()


def get_tasks_by_subject(db: Session, subject_type: str, subject_id: int) -> list:
    return db.query(TaskConfig).filter(
        TaskConfig.subject_type == subject_type,
        TaskConfig.subject_id == subject_id,
        TaskConfig.is_active == True,
    ).all()

def create_task(db: Session, parent_id: int, task: TaskConfigCreate) -> TaskConfig:
    reward_score = task.score if task.score is not None else task.reward_score
    cycle_type = task.frequency_type if task.frequency_type is not None else task.cycle_type
    
    stype = getattr(task, "subject_type", None) or "child"
    sid = getattr(task, "subject_id", None)
    if sid is None:
        sid = task.child_id
    db_task = TaskConfig(
        parent_id=parent_id,
        child_id=task.child_id if stype == "child" else None,
        subject_type=stype,
        subject_id=sid,
        task_name=task.task_name,
        task_type=task.task_type or "check",
        cycle_type=cycle_type or "daily",
        reward_score=reward_score or 0.0,
        penalty_score=task.penalty_score,
        description=task.description
    )
    db.add(db_task)
    db.commit()
    db.refresh(db_task)
    return db_task

def update_task(db: Session, task_id: int, parent_id: int, task: TaskConfigUpdate) -> TaskConfig:
    db_task = get_task_by_id(db, task_id)
    if db_task and db_task.parent_id == parent_id:
        if task.task_name:
            db_task.task_name = task.task_name
        if task.task_type:
            db_task.task_type = task.task_type
        if task.cycle_type:
            db_task.cycle_type = task.cycle_type
        if task.reward_score is not None:
            db_task.reward_score = task.reward_score
        if task.penalty_score is not None:
            db_task.penalty_score = task.penalty_score
        if task.description is not None:
            db_task.description = task.description
        if task.is_active is not None:
            db_task.is_active = task.is_active
        db.commit()
        db.refresh(db_task)
    return db_task

def delete_task(db: Session, task_id: int, parent_id: int) -> bool:
    db_task = get_task_by_id(db, task_id)
    if db_task and db_task.parent_id == parent_id:
        db_task.is_active = False
        db.commit()
        return True
    return False

def create_check_record(
    db: Session,
    record: DailyCheckRecordCreate,
    score_change: float = 0.0,
    review_status: int = 0,
    pending_score: float = 0.0,
) -> DailyCheckRecord:
    image_urls_str = json.dumps(record.image_urls) if record.image_urls else None
    stype = getattr(record, "subject_type", None) or "child"
    sid = getattr(record, "subject_id", None)
    if sid is None:
        sid = record.child_id
    db_record = DailyCheckRecord(
        child_id=record.child_id if stype == "child" else None,
        subject_type=stype,
        subject_id=sid,
        task_id=record.task_id,
        check_type=record.check_type,
        content=record.content,
        image_urls=image_urls_str,
        score_change=score_change,
        review_status=review_status,
        pending_score=pending_score,
        check_time=datetime.now(),
    )
    db.add(db_record)
    db.commit()
    db.refresh(db_record)
    return db_record

def get_check_records_by_child(db: Session, child_id: int, page: int = 1, page_size: int = 20) -> list:
    offset = (page - 1) * page_size
    return db.query(DailyCheckRecord).filter(
        DailyCheckRecord.child_id == child_id
    ).order_by(DailyCheckRecord.check_time.desc()).offset(offset).limit(page_size).all()


def get_check_records_by_subject(db: Session, subject_type: str, subject_id: int,
                                 page: int = 1, page_size: int = 20) -> list:
    offset = (page - 1) * page_size
    return db.query(DailyCheckRecord).filter(
        DailyCheckRecord.subject_type == subject_type,
        DailyCheckRecord.subject_id == subject_id,
    ).order_by(DailyCheckRecord.check_time.desc()).offset(offset).limit(page_size).all()

def get_check_records_by_date(db: Session, child_id: int, start_date: datetime, end_date: datetime) -> list:
    return db.query(DailyCheckRecord).filter(
        DailyCheckRecord.child_id == child_id,
        DailyCheckRecord.check_time >= start_date,
        DailyCheckRecord.check_time <= end_date
    ).all()


# ============ 打卡奖励配置 CRUD ============

# 默认打卡奖励配置（家长首次使用时自动创建）
DEFAULT_CHECK_REWARDS = {
    "homework": 5.0,    # 作业专注
    "snack": 2.0,       # 零食记录
    "mood": 3.0,        # 情绪打卡
    "companion": 4.0,   # 亲子陪伴
}


def get_check_reward_config(db: Session, parent_id: int, check_type: str) -> CheckRewardConfig:
    return db.query(CheckRewardConfig).filter(
        CheckRewardConfig.parent_id == parent_id,
        CheckRewardConfig.check_type == check_type,
        CheckRewardConfig.is_active == True
    ).first()


def get_check_reward_configs_by_parent(db: Session, parent_id: int) -> list:
    configs = db.query(CheckRewardConfig).filter(
        CheckRewardConfig.parent_id == parent_id,
        CheckRewardConfig.is_active == True
    ).all()
    # 如果家长没有任何配置，自动初始化默认配置
    if not configs:
        configs = init_default_check_rewards(db, parent_id)
    return configs


def init_default_check_rewards(db: Session, parent_id: int) -> list:
    """为家长初始化默认打卡奖励配置（优先读取后台系统配置）"""
    rewards = dict(DEFAULT_CHECK_REWARDS)
    try:
        from app.crud.habit import get_system_value
        import json as _json
        raw = get_system_value(db, "default_check_rewards", "")
        if raw:
            parsed = _json.loads(raw)
            if isinstance(parsed, dict):
                for k, v in parsed.items():
                    if k in rewards:
                        rewards[k] = float(v)
    except Exception:
        pass

    created = []
    for check_type, reward_score in rewards.items():
        existing = db.query(CheckRewardConfig).filter(
            CheckRewardConfig.parent_id == parent_id,
            CheckRewardConfig.check_type == check_type
        ).first()
        if not existing:
            config = CheckRewardConfig(
                parent_id=parent_id,
                check_type=check_type,
                reward_score=reward_score,
                is_active=True
            )
            db.add(config)
            created.append(config)
    db.commit()
    for c in created:
        db.refresh(c)
    return created


def create_check_reward_config(db: Session, parent_id: int, config: CheckRewardConfigCreate) -> CheckRewardConfig:
    # 如果同类型配置已存在（包括已删除的），更新它
    existing = db.query(CheckRewardConfig).filter(
        CheckRewardConfig.parent_id == parent_id,
        CheckRewardConfig.check_type == config.check_type
    ).first()
    if existing:
        existing.reward_score = config.reward_score
        existing.is_active = True
        db.commit()
        db.refresh(existing)
        return existing
    db_config = CheckRewardConfig(
        parent_id=parent_id,
        check_type=config.check_type,
        reward_score=config.reward_score
    )
    db.add(db_config)
    db.commit()
    db.refresh(db_config)
    return db_config


def update_check_reward_config(db: Session, config_id: int, parent_id: int, config: CheckRewardConfigUpdate) -> CheckRewardConfig:
    db_config = db.query(CheckRewardConfig).filter(
        CheckRewardConfig.id == config_id,
        CheckRewardConfig.parent_id == parent_id
    ).first()
    if db_config:
        if config.reward_score is not None:
            db_config.reward_score = config.reward_score
        if config.is_active is not None:
            db_config.is_active = config.is_active
        db.commit()
        db.refresh(db_config)
    return db_config


def delete_check_reward_config(db: Session, config_id: int, parent_id: int) -> bool:
    db_config = db.query(CheckRewardConfig).filter(
        CheckRewardConfig.id == config_id,
        CheckRewardConfig.parent_id == parent_id
    ).first()
    if db_config:
        db_config.is_active = False
        db.commit()
        return True
    return False
