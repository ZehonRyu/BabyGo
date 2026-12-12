import json
from sqlalchemy.orm import Session
from datetime import datetime, timedelta
from sqlalchemy import func

from app.models.habit import ChildHabitSetting, SystemConfig
from app.models.task import DailyCheckRecord
from app.schemas.habit import HabitSettingUpdate, parse_json_list, parse_json_dict

DEFAULT_TYPES = ["homework", "snack", "mood", "companion"]
DEFAULT_LIMITS = {"homework": 3, "snack": 2, "mood": 5, "companion": 2}
DEFAULT_ENCOURAGEMENT = "今天也要做最棒的自己！"

DEFAULT_SYSTEM_CONFIGS = [
    ("default_check_rewards", json.dumps({
        "homework": 5, "snack": 2, "mood": 3, "companion": 4
    }, ensure_ascii=False), "新家长默认打卡奖励星星"),
    ("max_children_per_parent", "2", "每个家长最多可创建儿童数（硬上限 2）"),
    ("maintenance_mode", "false", "维护模式开关 true/false"),
    ("maintenance_message", "系统维护中，请稍后再试", "维护提示文案"),
    ("kid_fallback_encouragement", "你真棒，继续加油！", "无家长鼓励语时的默认文案"),
    ("platform_announcement", "", "家长端/儿童端顶部公告（可空）"),
    ("app_latest_version", "1.2.0", "客户端最新版本号"),
    ("app_latest_build", "3", "客户端最新 build 号"),
    ("app_min_supported_build", "1", "低于此 build 强制更新"),
    ("app_force_update", "false", "是否强制更新"),
    ("app_apk_url", "", "APK 下载地址（局域网或公网 URL）"),
    ("app_release_notes", "小星权限与专注流、打卡补齐、自动更新", "更新说明"),
]


def ensure_system_configs(db: Session):
    for key, value, desc in DEFAULT_SYSTEM_CONFIGS:
        exists = db.query(SystemConfig).filter(SystemConfig.key == key).first()
        if not exists:
            db.add(SystemConfig(key=key, value=value, description=desc))
    db.commit()


def get_system_configs(db: Session) -> list:
    ensure_system_configs(db)
    return db.query(SystemConfig).order_by(SystemConfig.key.asc()).all()


def upsert_system_configs(db: Session, items: list) -> list:
    ensure_system_configs(db)
    for item in items:
        row = db.query(SystemConfig).filter(SystemConfig.key == item.key).first()
        if row:
            row.value = item.value
            if item.description is not None:
                row.description = item.description
        else:
            db.add(SystemConfig(key=item.key, value=item.value, description=item.description))
    db.commit()
    return get_system_configs(db)


def get_system_value(db: Session, key: str, default: str = "") -> str:
    ensure_system_configs(db)
    row = db.query(SystemConfig).filter(SystemConfig.key == key).first()
    return row.value if row else default


def get_or_create_habit(db: Session, child_id: int, parent_id: int) -> ChildHabitSetting:
    row = db.query(ChildHabitSetting).filter(ChildHabitSetting.child_id == child_id).first()
    if row:
        return row
    # 新孩子：默认奖励可参考全局配置
    row = ChildHabitSetting(
        child_id=child_id,
        parent_id=parent_id,
        enabled_types=json.dumps(DEFAULT_TYPES, ensure_ascii=False),
        daily_goal=3,
        daily_limits=json.dumps(DEFAULT_LIMITS, ensure_ascii=False),
        encouragement=get_system_value(db, "kid_fallback_encouragement", DEFAULT_ENCOURAGEMENT),
        allow_kid_note=True,
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return row


def update_habit(db: Session, child_id: int, parent_id: int, data: HabitSettingUpdate) -> ChildHabitSetting:
    row = get_or_create_habit(db, child_id, parent_id)
    if data.enabled_types is not None:
        cleaned = [t for t in data.enabled_types if t in DEFAULT_TYPES]
        row.enabled_types = json.dumps(cleaned or DEFAULT_TYPES, ensure_ascii=False)
    if data.daily_goal is not None:
        row.daily_goal = data.daily_goal
    if data.daily_limits is not None:
        limits = {}
        for k, v in data.daily_limits.items():
            if k in DEFAULT_TYPES:
                limits[k] = max(1, min(20, int(v)))
        row.daily_limits = json.dumps({**DEFAULT_LIMITS, **limits}, ensure_ascii=False)
    if data.encouragement is not None:
        row.encouragement = data.encouragement.strip() or DEFAULT_ENCOURAGEMENT
    if data.allow_kid_note is not None:
        row.allow_kid_note = data.allow_kid_note
    if data.require_review is not None:
        row.require_review = data.require_review
    db.commit()
    db.refresh(row)
    return row


def habit_to_dict(row: ChildHabitSetting) -> dict:
    return {
        "id": row.id,
        "child_id": row.child_id,
        "parent_id": row.parent_id,
        "enabled_types": parse_json_list(row.enabled_types, DEFAULT_TYPES),
        "daily_goal": row.daily_goal or 3,
        "daily_limits": parse_json_dict(row.daily_limits, DEFAULT_LIMITS),
        "encouragement": row.encouragement or DEFAULT_ENCOURAGEMENT,
        "allow_kid_note": bool(row.allow_kid_note),
        "require_review": bool(getattr(row, "require_review", False)),
    }


def count_today_by_type(db: Session, child_id: int) -> dict:
    today_start = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    today_end = today_start + timedelta(days=1)
    rows = (
        db.query(DailyCheckRecord.check_type, func.count(DailyCheckRecord.id))
        .filter(
            DailyCheckRecord.child_id == child_id,
            DailyCheckRecord.check_time >= today_start,
            DailyCheckRecord.check_time < today_end,
        )
        .group_by(DailyCheckRecord.check_type)
        .all()
    )
    return {t: int(c) for t, c in rows}


def build_today_plan(db: Session, child_id: int, parent_id: int) -> dict:
    habit = habit_to_dict(get_or_create_habit(db, child_id, parent_id))
    today_by_type = count_today_by_type(db, child_id)
    today_total = sum(today_by_type.values())
    enabled = habit["enabled_types"]
    limits = habit["daily_limits"]
    items = []
    for t in enabled:
        used = today_by_type.get(t, 0)
        limit = int(limits.get(t, 3))
        items.append({
            "check_type": t,
            "used": used,
            "limit": limit,
            "remaining": max(0, limit - used),
            "done": used > 0,
        })
    goal = habit["daily_goal"]
    return {
        "habit": habit,
        "today_total": today_total,
        "daily_goal": goal,
        "goal_progress": min(today_total, goal),
        "goal_reached": today_total >= goal,
        "items": items,
        "announcement": get_system_value(db, "platform_announcement", ""),
    }


def validate_check_allowed(db: Session, child_id: int, parent_id: int, check_type: str) -> None:
    from fastapi import HTTPException, status
    habit = habit_to_dict(get_or_create_habit(db, child_id, parent_id))
    if check_type not in habit["enabled_types"]:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="家长未开启该打卡类型")
    today_by_type = count_today_by_type(db, child_id)
    used = today_by_type.get(check_type, 0)
    limit = int(habit["daily_limits"].get(check_type, 3))
    if used >= limit:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"今日该类型打卡已达上限（{limit}次），明天再来吧～",
        )
