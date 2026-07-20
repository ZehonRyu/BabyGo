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

def create_tomato_focus(db: Session, tomato: TomatoFocusCreate) -> TomatoFocusRecord:
    now = datetime.now()
    plan_end_time = now + timedelta(minutes=tomato.plan_duration_minutes)
    db_tomato = TomatoFocusRecord(
        child_id=tomato.child_id,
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

def get_tomato_records_by_date(db: Session, child_id: int, start_date: datetime, end_date: datetime) -> list:
    return db.query(TomatoFocusRecord).filter(
        TomatoFocusRecord.child_id == child_id,
        TomatoFocusRecord.start_time >= start_date,
        TomatoFocusRecord.start_time <= end_date
    ).all()

def stop_tomato_focus(db: Session, tomato_id: int, status: int = 2) -> TomatoFocusRecord:
    db_tomato = get_tomato_by_id(db, tomato_id)
    if db_tomato and db_tomato.focus_status == 1:
        db_tomato.real_end_time = datetime.now()
        db_tomato.focus_status = status
        db_tomato.lock_status = False
        db.commit()
        db.refresh(db_tomato)
    return db_tomato
