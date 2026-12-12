from sqlalchemy.orm import Session
from app.models.tomato import TomatoFocusRecord
from app.schemas.tomato import TomatoFocusCreate, TomatoFocusUpdate
from datetime import datetime, timedelta

def get_tomato_by_id(db: Session, tomato_id: int) -> TomatoFocusRecord:
    return db.query(TomatoFocusRecord).filter(TomatoFocusRecord.id == tomato_id).first()

def get_active_tomato_by_child(db: Session, child_id: int) -> TomatoFocusRecord:
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.child_id == child_id,
        TomatoFocusRecord.focus_status == 1
    ).first()


def get_active_tomato_by_subject(db: Session, subject_type: str, subject_id: int) -> TomatoFocusRecord:
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.subject_type == subject_type,
        TomatoFocusRecord.subject_id == subject_id,
        TomatoFocusRecord.focus_status == 1,
    ).first()

def create_tomato_focus(db: Session, tomato: TomatoFocusCreate) -> TomatoFocusRecord:
    now = datetime.now()
    plan_end_time = now + timedelta(minutes=tomato.plan_duration_minutes)
    stype = getattr(tomato, "subject_type", None) or "child"
    sid = getattr(tomato, "subject_id", None)
    if sid is None:
        sid = tomato.child_id
    db_tomato = TomatoFocusRecord(
        child_id=tomato.child_id if stype == "child" else None,
        subject_type=stype,
        subject_id=sid,
        task_id=tomato.task_id,
        start_time=now,
        plan_end_time=plan_end_time,
        focus_status=1,
        device_type=tomato.device_type,
        lock_status=True
    )
    db.add(db_tomato)
    db.commit()
    db.refresh(db_tomato)
    return db_tomato

def update_tomato_focus(db: Session, tomato_id: int, update_data: TomatoFocusUpdate) -> TomatoFocusRecord:
    db_tomato = get_tomato_by_id(db, tomato_id)
    if db_tomato:
        if update_data.real_end_time:
            db_tomato.real_end_time = update_data.real_end_time
        if update_data.focus_status is not None:
            db_tomato.focus_status = update_data.focus_status
        if update_data.score is not None:
            db_tomato.score = update_data.score
        if update_data.lock_status is not None:
            db_tomato.lock_status = update_data.lock_status
        db.commit()
        db.refresh(db_tomato)
    return db_tomato

def get_tomato_records_by_child(db: Session, child_id: int, page: int = 1, page_size: int = 20) -> list:
    offset = (page - 1) * page_size
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.child_id == child_id
    ).order_by(TomatoFocusRecord.start_time.desc()).offset(offset).limit(page_size).all()


def get_tomato_records_by_subject(db: Session, subject_type: str, subject_id: int,
                                  page: int = 1, page_size: int = 20) -> list:
    offset = (page - 1) * page_size
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.subject_type == subject_type,
        TomatoFocusRecord.subject_id == subject_id,
    ).order_by(TomatoFocusRecord.start_time.desc()).offset(offset).limit(page_size).all()

def get_tomato_records_by_date(db: Session, child_id: int, start_date: datetime, end_date: datetime) -> list:
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.child_id == child_id,
        TomatoFocusRecord.start_time >= start_date,
        TomatoFocusRecord.start_time <= end_date
    ).all()

_WEEKDAY_CN = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]


def _record_minutes(record: TomatoFocusRecord) -> int:
    """一条专注记录实际坐了多久。设备休眠导致时间戳异常时退回计划时长。"""
    begin = record.start_time
    if not begin:
        return 0
    end = record.real_end_time
    if end is None and record.focus_status == 2:
        end = record.plan_end_time
    if end is None:
        return 0
    minutes = int((end - begin).total_seconds() // 60)
    if minutes <= 0 and record.plan_end_time:
        minutes = int((record.plan_end_time - begin).total_seconds() // 60)
    # 单次专注超过 8 小时基本是忘了关，不计入时长
    return max(0, min(minutes, 8 * 60))


def _focus_streak(db: Session, subject_type: str, subject_id: int, today) -> int:
    since = datetime.combine(today - timedelta(days=180), datetime.min.time())
    rows = db.query(TomatoFocusRecord.start_time).filter(
        TomatoFocusRecord.subject_type == subject_type,
        TomatoFocusRecord.subject_id == subject_id,
        TomatoFocusRecord.focus_status == 2,
        TomatoFocusRecord.start_time >= since,
    ).all()
    dayset = {row[0].date() for row in rows if row[0]}
    # 今天还没练不算断签，从昨天往回数
    cursor = today if today in dayset else today - timedelta(days=1)
    streak = 0
    while cursor in dayset and streak < 365:
        streak += 1
        cursor -= timedelta(days=1)
    return streak


def focus_summary(db: Session, subject_type: str, subject_id: int, days: int = 7) -> dict:
    """专注看板：今日、近 N 天分布、连续天数、最近记录。"""
    days = max(1, min(days, 60))
    now = datetime.now()
    today = now.date()
    start_day = today - timedelta(days=days - 1)
    start_dt = datetime.combine(start_day, datetime.min.time())
    rows = db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.subject_type == subject_type,
        TomatoFocusRecord.subject_id == subject_id,
        TomatoFocusRecord.start_time >= start_dt,
    ).all()

    buckets = {}
    for i in range(days):
        d = start_day + timedelta(days=i)
        buckets[d] = {
            "date": d.isoformat(),
            "label": _WEEKDAY_CN[d.weekday()],
            "minutes": 0,
            "count": 0,
        }

    recent = []
    for r in rows:
        minutes = _record_minutes(r)
        day = r.start_time.date() if r.start_time else None
        bucket = buckets.get(day)
        if bucket is not None:
            bucket["minutes"] += minutes
            if r.focus_status == 2:
                bucket["count"] += 1
        if minutes > 0 and len(recent) < 20:
            recent.append({
                "id": r.id,
                "date": day.isoformat() if day else "",
                "start_time": r.start_time.isoformat() if r.start_time else "",
                "minutes": minutes,
                "status": r.focus_status,
            })

    recent.sort(key=lambda item: item["start_time"], reverse=True)
    day_list = list(buckets.values())
    today_bucket = buckets.get(today) or {"minutes": 0, "count": 0}
    return {
        "days": day_list,
        "today_minutes": today_bucket["minutes"],
        "today_count": today_bucket["count"],
        "total_minutes": sum(b["minutes"] for b in day_list),
        "total_count": sum(b["count"] for b in day_list),
        "best_minutes": max([b["minutes"] for b in day_list] or [0]),
        "streak": _focus_streak(db, subject_type, subject_id, today),
        "recent": recent[:12],
    }


def stop_tomato_focus(db: Session, tomato_id: int, status: int = 2) -> TomatoFocusRecord:
    db_tomato = get_tomato_by_id(db, tomato_id)
    if db_tomato and db_tomato.focus_status == 1:
        db_tomato.real_end_time = datetime.now()
        db_tomato.focus_status = status
        db_tomato.lock_status = False
        db.commit()
        db.refresh(db_tomato)
    return db_tomato
