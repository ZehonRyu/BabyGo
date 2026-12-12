"""统一主体：打卡、番茄、任务、统计都按「谁做的」记账，不再只认孩子。

主体三种写法，接口层统一成 (subject_type, subject_id)：
- 不传 → 自己（subject_type=user, subject_id=当前用户 id）
- subject_type=user, subject_id=某用户 → 搭档；必须是同一段关系里的成员
- subject_type=child, subject_id=孩子档案 id → 孩子；必须是自己名下的档案

child_id 参数仍接受（老客户端），等价于 subject_type=child。
"""
from typing import Optional, Tuple

from fastapi import HTTPException, status
from sqlalchemy.orm import Session

from app.crud.child import get_child_by_id
from app.models.bond import Bond, BondMember


def resolve_subject(
    db: Session,
    user_id: int,
    subject_type: Optional[str] = None,
    subject_id: Optional[int] = None,
    child_id: Optional[int] = None,
) -> Tuple[str, int]:
    """返回归一后的 (subject_type, subject_id)，无权访问时抛 404。"""
    if child_id is not None and not subject_id:
        subject_type, subject_id = "child", child_id
    if not subject_type:
        subject_type, subject_id = "user", user_id
    if subject_id is None:
        subject_id = user_id
    subject_type = str(subject_type).lower()

    if subject_type == "child":
        child = get_child_by_id(db, int(subject_id))
        if not child or child.parent_id != user_id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
        return "child", int(subject_id)

    if subject_type in ("user", "self"):
        sid = int(subject_id)
        if sid == user_id:
            return "user", sid
        # 搭档：必须是同一段有效关系里的成员
        active = db.query(Bond.id).join(
            BondMember, BondMember.bond_id == Bond.id
        ).filter(
            Bond.state == "active",
            BondMember.user_id == user_id,
            BondMember.state == "active",
        ).subquery()
        allowed = db.query(BondMember.id).filter(
            BondMember.bond_id.in_(active),
            BondMember.user_id == sid,
            BondMember.state == "active",
        ).first()
        if not allowed:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有这段关系")
        return "user", sid

    raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="主体类型不认识")


def subject_to_child_id(subject_type: str, subject_id: int) -> Optional[int]:
    """兼容列：只有孩子主体才写 child_id。"""
    return subject_id if subject_type == "child" else None
