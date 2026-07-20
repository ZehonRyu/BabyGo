from sqlalchemy.orm import Session
from app.models.promise import PromiseRecord
from app.schemas.promise import PromiseRecordCreate, PromiseRecordUpdate

def get_promise_by_id(db: Session, promise_id: int) -> PromiseRecord:
    return db.query(PromiseRecord).filter(PromiseRecord.id == promise_id).first()

def get_promises_by_parent(db: Session, parent_id: int) -> list:
    return db.query(PromiseRecord).filter(PromiseRecord.parent_id == parent_id).order_by(
        PromiseRecord.created_at.desc()
    ).all()

def get_promises_by_child(db: Session, child_id: int) -> list:
    return db.query(PromiseRecord).filter(PromiseRecord.child_id == child_id, PromiseRecord.status == 1).order_by(
        PromiseRecord.created_at.desc()
    ).all()

def create_promise(db: Session, parent_id: int, promise: PromiseRecordCreate) -> PromiseRecord:
    db_promise = PromiseRecord(
        parent_id=parent_id,
        child_id=promise.child_id,
        title=promise.title,
        content=promise.content,
        reward_rule=promise.reward_rule,
        penalty_rule=promise.penalty_rule,
        signature_image=promise.signature_image,
        start_date=promise.start_date,
        end_date=promise.end_date
    )
    db.add(db_promise)
    db.commit()
    db.refresh(db_promise)
    return db_promise

def update_promise(db: Session, promise_id: int, parent_id: int, promise: PromiseRecordUpdate) -> PromiseRecord:
    db_promise = get_promise_by_id(db, promise_id)
    if db_promise and db_promise.parent_id == parent_id:
        if promise.title:
            db_promise.title = promise.title
        if promise.content:
            db_promise.content = promise.content
        if promise.reward_rule is not None:
            db_promise.reward_rule = promise.reward_rule
        if promise.penalty_rule is not None:
            db_promise.penalty_rule = promise.penalty_rule
        if promise.signature_image:
            db_promise.signature_image = promise.signature_image
        if promise.status is not None:
            db_promise.status = promise.status
        db.commit()
        db.refresh(db_promise)
    return db_promise

def delete_promise(db: Session, promise_id: int, parent_id: int) -> bool:
    db_promise = get_promise_by_id(db, promise_id)
    if db_promise and db_promise.parent_id == parent_id:
        db_promise.status = 0
        db.commit()
        return True
    return False
