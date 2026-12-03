from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from datetime import datetime, timedelta
from app.schemas.tomato import TomatoFocusCreate, TomatoFocusResponse, TomatoRemoteStop, TomatoStatusResponse
from app.crud.tomato import create_tomato_focus, get_active_tomato_by_child, stop_tomato_focus, get_tomato_records_by_child, get_tomato_by_id
from app.crud.child import get_child_by_id, update_child_score
from app.crud.reward import create_score_flow
from app.crud.task import get_task_by_id
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/tomato", tags=["tomato"])

@router.post("", response_model=TomatoFocusResponse)
def start_tomato(tomato: TomatoFocusCreate, current_user = Depends(get_current_parent_user), 
                 db: Session = Depends(get_db)):
    child = get_child_by_id(db, tomato.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    
    active_tomato = get_active_tomato_by_child(db, tomato.child_id)
    if active_tomato:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="已有正在进行的专注任务")
    
    return create_tomato_focus(db, tomato)

@router.get("/status", response_model=TomatoStatusResponse)
def get_tomato_status(child_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    
    tomato = get_active_tomato_by_child(db, child_id)
    if not tomato:
        return {
            "active": False,
            "tomato_id": None,
            "child_id": child_id,
            "child_name": child.name,
            "task_name": None,
            "start_time": None,
            "plan_end_time": None,
            "remaining_seconds": 0,
            "focus_status": 0,
            "device_type": None,
            "lock_status": False,
        }
    
    now = datetime.now()
    remaining = max(0, int((tomato.plan_end_time - now).total_seconds()))
    
    task_name = None
    if tomato.task_id:
        task = get_task_by_id(db, tomato.task_id)
        if task:
            task_name = task.task_name
    
    return {
        "active": True,
        "tomato_id": tomato.id,
        "child_id": tomato.child_id,
        "child_name": child.name,
        "task_name": task_name,
        "start_time": tomato.start_time,
        "plan_end_time": tomato.plan_end_time,
        "remaining_seconds": remaining,
        "focus_status": tomato.focus_status,
        "device_type": tomato.device_type,
        "lock_status": tomato.lock_status,
    }

@router.get("/list", response_model=list[TomatoFocusResponse])
def list_tomato_records(child_id: int, page: int = 1, page_size: int = 20, 
                        current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    child = get_child_by_id(db, child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    return get_tomato_records_by_child(db, child_id, page, page_size)

@router.get("/{tomato_id}", response_model=TomatoFocusResponse)
def get_tomato(tomato_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    tomato = get_tomato_by_id(db, tomato_id)
    if not tomato:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="专注任务不存在")
    
    child = get_child_by_id(db, tomato.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权访问")
    
    return tomato

@router.put("/{tomato_id}/stop", response_model=TomatoFocusResponse)
def stop_tomato(tomato_id: int, status: int = 2, current_user = Depends(get_current_parent_user), 
                db: Session = Depends(get_db)):
    tomato = get_tomato_by_id(db, tomato_id)
    if not tomato:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="专注任务不存在")
    
    child = get_child_by_id(db, tomato.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权操作")
    
    if tomato.focus_status != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="任务已结束")
    
    task = None
    if tomato.task_id:
        task = get_task_by_id(db, tomato.task_id)
    
    score_change = 0.0
    if status == 2 and task:
        score_change = float(task.reward_score or 0)
    elif status == 4 and task:
        score_change = -float(task.penalty_score or 0)
    
    # 必须在更新积分前记录余额，否则流水 balance_before 错误
    balance_before = float(child.available_score or 0)
    updated_tomato = stop_tomato_focus(db, tomato_id, status)
    
    if score_change != 0:
        update_child_score(db, tomato.child_id, score_change)
        create_score_flow(
            db, tomato.child_id, balance_before, score_change,
            "reward" if score_change > 0 else "penalty", "tomato",
            tomato_id, f"番茄专注{'奖励' if score_change > 0 else '扣减'}积分",
        )
    
    return updated_tomato

@router.post("/remote/stop", response_model=dict)
def remote_stop_tomato(stop_data: TomatoRemoteStop, current_user = Depends(require_parent_session), 
                       db: Session = Depends(get_db)):
    tomato = get_tomato_by_id(db, stop_data.tomato_id)
    if not tomato:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="专注任务不存在")
    
    child = get_child_by_id(db, tomato.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权操作")
    
    if tomato.focus_status != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="任务已结束")
    
    stop_tomato_focus(db, stop_data.tomato_id, 3)
    
    return {"message": "远程终止成功", "tomato_id": stop_data.tomato_id}
