from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from app.schemas.promise import PromiseRecordCreate, PromiseRecordUpdate, PromiseRecordResponse
from app.crud.promise import create_promise, get_promises_by_parent, get_promises_by_child, get_promise_by_id, update_promise, delete_promise
from app.crud.child import get_child_by_id
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/promise", tags=["promise"])

@router.post("", response_model=PromiseRecordResponse)
def create_promise_record(promise: PromiseRecordCreate, current_user = Depends(require_parent_session), 
                          db: Session = Depends(get_db)):
    child = get_child_by_id(db, promise.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    
    return create_promise(db, current_user.id, promise)

@router.get("", response_model=list[PromiseRecordResponse])
def list_promises(child_id: int = None, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    if child_id:
        child = get_child_by_id(db, child_id)
        if not child or child.parent_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
        return get_promises_by_child(db, child_id)
    return get_promises_by_parent(db, current_user.id)

@router.get("/{promise_id}", response_model=PromiseRecordResponse)
def get_promise_record(promise_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    promise = get_promise_by_id(db, promise_id)
    if not promise or promise.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    return promise

@router.put("/{promise_id}", response_model=PromiseRecordResponse)
def update_promise_record(promise_id: int, promise: PromiseRecordUpdate, 
                          current_user = Depends(require_parent_session), db: Session = Depends(get_db)):
    updated_promise = update_promise(db, promise_id, current_user.id, promise)
    if not updated_promise:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    return updated_promise

@router.post("/{promise_id}/accept", response_model=PromiseRecordResponse)
def accept_promise(promise_id: int, current_user=Depends(get_current_parent_user),
                   db: Session = Depends(get_db)):
    """孩子确认承诺（儿童端共用家长 token）"""
    from datetime import datetime
    promise = get_promise_by_id(db, promise_id)
    if not promise or promise.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    child = get_child_by_id(db, promise.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    if promise.kid_accepted:
        return promise
    promise.kid_accepted = True
    promise.kid_accepted_at = datetime.now()
    db.commit()
    db.refresh(promise)
    return promise


@router.delete("/{promise_id}", response_model=dict)
def delete_promise_record(promise_id: int, current_user = Depends(require_parent_session), 
                          db: Session = Depends(get_db)):
    success = delete_promise(db, promise_id, current_user.id)
    if not success:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    return {"message": "删除成功"}
