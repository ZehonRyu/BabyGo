from sqlalchemy.orm import Session
from app.models.user import ParentUser
from app.schemas.user import ParentUserCreate
from app.utils.security import get_password_hash, verify_password
from datetime import datetime

def get_user_by_phone(db: Session, phone: str) -> ParentUser:
    return db.query(ParentUser).filter(ParentUser.phone == phone).first()

def get_user_by_id(db: Session, user_id: int) -> ParentUser:
    return db.query(ParentUser).filter(ParentUser.id == user_id).first()

def create_user(db: Session, user: ParentUserCreate) -> ParentUser:
    db_user = ParentUser(
        phone=user.phone,
        password_hash=get_password_hash(user.password),
        nickname=user.nickname or f"家长{user.phone[-4:]}"
    )
    db.add(db_user)
    db.commit()
    db.refresh(db_user)
    return db_user

def authenticate_user(db: Session, phone: str, password: str) -> ParentUser:
    user = get_user_by_phone(db, phone)
    if not user or not verify_password(password, user.password_hash):
        return None
    return user

def update_last_login(db: Session, user_id: int) -> None:
    user = get_user_by_id(db, user_id)
    if user:
        user.last_login_at = datetime.now()
        db.commit()

def update_user_info(db: Session, user_id: int, nickname: str = None, avatar_url: str = None) -> ParentUser:
    user = get_user_by_id(db, user_id)
    if user:
        if nickname:
            user.nickname = nickname
        if avatar_url:
            user.avatar_url = avatar_url
        db.commit()
        db.refresh(user)
    return user


def delete_user(db: Session, user_id: int) -> None:
    user = get_user_by_id(db, user_id)
    if not user:
        return
    db.delete(user)
    db.commit()
