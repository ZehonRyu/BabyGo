from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import func as sa_func
from sqlalchemy.orm import Session
from app.schemas.child import ChildInfoCreate, ChildInfoUpdate, ChildInfoResponse
from app.crud.child import create_child, get_children_by_parent, get_child_by_id, update_child, delete_child
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session, require_guardian
from app.models.child import ChildInfo
from app.models.user import ParentUser

router = APIRouter(prefix="/api/child", tags=["child"])

# 一个手机号最多两个孩子：硬上限，不受后台配置放大。
# 停用（status=False）的档案不占槽位，历史数据保留在旧档案上。
MAX_CHILDREN_HARD_CAP = 2

@router.post("", response_model=ChildInfoResponse)
def create_child_info(child: ChildInfoCreate, current_user = Depends(require_guardian), 
                      db: Session = Depends(get_db)):
    from app.crud.habit import get_system_value
    # 行锁：并发提交时串行化，避免两个请求同时通过计数校验写出第 3 个
    db.query(ParentUser.id).filter(ParentUser.id == current_user.id).with_for_update().first()
    configured = int(get_system_value(db, "max_children_per_parent", "2") or 2)
    limit = min(configured, MAX_CHILDREN_HARD_CAP)
    used = db.query(sa_func.count(ChildInfo.id)).filter(
        ChildInfo.parent_id == current_user.id,
        ChildInfo.status == True,
    ).scalar() or 0
    if used >= limit:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"每个手机号最多添加 {limit} 个孩子，请先停用不再使用的档案",
        )
    created = create_child(db, current_user.id, child)
    from app.crud.habit import get_or_create_habit
    get_or_create_habit(db, created.id, current_user.id)
    return created

@router.get("", response_model=list[ChildInfoResponse])
def list_children(current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    return get_children_by_parent(db, current_user.id)

@router.get("/{child_id}", response_model=ChildInfoResponse)
def get_child(child_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return child

@router.put("/{child_id}", response_model=ChildInfoResponse)
def update_child_info(child_id: int, child: ChildInfoUpdate, current_user = Depends(require_guardian), 
                      db: Session = Depends(get_db)):
    updated_child = update_child(db, child_id, current_user.id, child)
    if not updated_child:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return updated_child

@router.delete("/{child_id}", response_model=dict)
def delete_child_info(child_id: int, current_user = Depends(require_guardian), 
                      db: Session = Depends(get_db)):
    success = delete_child(db, child_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return {"message": "删除成功"}
