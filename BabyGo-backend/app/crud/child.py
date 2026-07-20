from sqlalchemy.orm import Session
from app.models.child import ChildInfo
from app.schemas.child import ChildInfoCreate, ChildInfoUpdate

def get_child_by_id(db: Session, child_id: int) -> ChildInfo:
    return db.query(ChildInfo).filter(ChildInfo.id == child_id).first()

def get_children_by_parent(db: Session, parent_id: int) -> list:
    return db.query(ChildInfo).filter(ChildInfo.parent_id == parent_id, ChildInfo.status == True).all()

def create_child(db: Session, parent_id: int, child: ChildInfoCreate) -> ChildInfo:
    db_child = ChildInfo(
        parent_id=parent_id,
        name=child.name,
        age=child.age,
        gender=child.gender,
        avatar_url=child.avatar_url
    )
    db.add(db_child)
    db.commit()
    db.refresh(db_child)
    return db_child

def update_child(db: Session, child_id: int, parent_id: int, child: ChildInfoUpdate) -> ChildInfo:
    db_child = get_child_by_id(db, child_id)
    if db_child and db_child.parent_id == parent_id:
        if child.name:
            db_child.name = child.name
        if child.age is not None:
            db_child.age = child.age
        if child.gender is not None:
            db_child.gender = child.gender
        if child.avatar_url:
            db_child.avatar_url = child.avatar_url
        db.commit()
        db.refresh(db_child)
    return db_child

def delete_child(db: Session, child_id: int, parent_id: int) -> bool:
    db_child = get_child_by_id(db, child_id)
    if db_child and db_child.parent_id == parent_id:
        db_child.status = False
        db.commit()
        return True
    return False

def update_child_score(db: Session, child_id: int, score_change: float) -> bool:
    db_child = get_child_by_id(db, child_id)
    if db_child:
        db_child.available_score = max(0, db_child.available_score + score_change)
        db_child.total_score = db_child.total_score + score_change
        db.commit()
        db.refresh(db_child)
        return True
    return False
