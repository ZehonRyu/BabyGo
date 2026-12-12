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
        # 与 crud/reward.py 保持一致：Numeric 列读出来是 Decimal，
        # 不先归一化成 float 就会 TypeError（审核/结算整笔回滚）；
        # total_score 是「累计获得」，扣分不该动它。
        delta = float(score_change or 0)
        db_child.available_score = max(0.0, float(db_child.available_score or 0) + delta)
        if delta > 0:
            db_child.total_score = float(db_child.total_score or 0) + delta
        db.commit()
        db.refresh(db_child)
        return True
    return False
