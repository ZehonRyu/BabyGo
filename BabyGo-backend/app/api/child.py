from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.schemas.child import ChildInfoCreate, ChildInfoUpdate, ChildInfoResponse
from app.crud.child import create_child, get_children_by_parent, get_child_by_id, update_child, delete_child
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/child", tags=["child"])

@router.post("", response_model=ChildInfoResponse)
def create_child_info(child: ChildInfoCreate, current_user = Depends(require_parent_session), 
                      db: Session = Depends(get_db)):
    from app.crud.habit import get_system_value
    max_children = int(get_system_value(db, "max_children_per_parent", "5") or 5)
    existing = get_children_by_parent(db, current_user.id)
    if len(existing) >= max_children:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"每个家长最多可添加 {max_children} 个儿童档案",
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
def update_child_info(child_id: int, child: ChildInfoUpdate, current_user = Depends(require_parent_session), 
                      db: Session = Depends(get_db)):
    updated_child = update_child(db, child_id, current_user.id, child)
    if not updated_child:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return updated_child

@router.delete("/{child_id}", response_model=dict)
def delete_child_info(child_id: int, current_user = Depends(require_parent_session), 
                      db: Session = Depends(get_db)):
    success = delete_child(db, child_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return {"message": "删除成功"}
