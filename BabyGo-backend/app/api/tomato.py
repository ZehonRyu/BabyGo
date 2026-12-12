from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from datetime import datetime, timedelta
from app.schemas.tomato import TomatoFocusCreate, TomatoFocusResponse, TomatoRemoteStop, TomatoStatusResponse
from app.crud.tomato import (
    create_tomato_focus, get_active_tomato_by_child, get_active_tomato_by_subject,
    stop_tomato_focus, get_tomato_records_by_child,
    get_tomato_records_by_subject, get_tomato_by_id, focus_summary,
)
from app.crud.child import get_child_by_id, update_child_score
from app.utils.subject import resolve_subject
from app.crud.reward import create_score_flow
from app.crud.task import get_task_by_id
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session

router = APIRouter(prefix="/api/tomato", tags=["tomato"])

def _subject_name(db, stype: str, sid: int) -> str:
    if stype == "child":
        child = get_child_by_id(db, sid)
        return child.name if child else ""
    from app.crud.user import get_user_by_id
    user = get_user_by_id(db, sid)
    return getattr(user, "nickname", None) or ("我" if user else "")


def _require_tomato_owner(db, tomato, user_id: int):
    """番茄记录的归属：自己的、搭档的、孩子的都按主体判，不再只看 child_id。"""
    stype = getattr(tomato, "subject_type", None) or "child"
    sid = getattr(tomato, "subject_id", None) or tomato.child_id
    try:
        resolved = resolve_subject(db, user_id, stype, sid)
    except HTTPException:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权操作")
    return resolved


@router.post("", response_model=TomatoFocusResponse)
def start_tomato(tomato: TomatoFocusCreate, current_user = Depends(get_current_parent_user),
                 db: Session = Depends(get_db)):
    stype, sid = resolve_subject(
        db, current_user.id, tomato.subject_type, tomato.subject_id, tomato.child_id,
    )
    tomato.subject_type, tomato.subject_id = stype, sid
    tomato.child_id = sid if stype == "child" else None

    active_tomato = get_active_tomato_by_subject(db, stype, sid)
    if active_tomato:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="已有正在进行的专注任务")

    return create_tomato_focus(db, tomato)

@router.get("/status", response_model=TomatoStatusResponse)
def get_tomato_status(child_id: int = None, subject_type: str = None, subject_id: int = None,
                      current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    stype, sid = resolve_subject(db, current_user.id, subject_type, subject_id, child_id)
    name = _subject_name(db, stype, sid)
    tomato = get_active_tomato_by_subject(db, stype, sid)
    if not tomato:
        return {
            "active": False,
            "tomato_id": None,
            "child_id": sid if stype == "child" else None,
            "child_name": name,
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
        "child_name": name,
        "task_name": task_name,
        "start_time": tomato.start_time,
        "plan_end_time": tomato.plan_end_time,
        "remaining_seconds": remaining,
        "focus_status": tomato.focus_status,
        "device_type": tomato.device_type,
        "lock_status": tomato.lock_status,
    }

@router.get("/list", response_model=list[TomatoFocusResponse])
def list_tomato_records(child_id: int = None, subject_type: str = None, subject_id: int = None,
                        page: int = 1, page_size: int = 20,
                        current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    stype, sid = resolve_subject(db, current_user.id, subject_type, subject_id, child_id)
    return get_tomato_records_by_subject(db, stype, sid, page, page_size)

@router.get("/summary", response_model=dict)
def get_tomato_summary(days: int = 7, child_id: int = None, subject_type: str = None,
                       subject_id: int = None,
                       current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """专注看板：不传 subject 就是「我自己」的专注数据。"""
    stype, sid = resolve_subject(db, current_user.id, subject_type, subject_id, child_id)
    return focus_summary(db, stype, sid, days)

@router.get("/{tomato_id}", response_model=TomatoFocusResponse)
def get_tomato(tomato_id: int, current_user = Depends(get_current_parent_user), db: Session = Depends(get_db)):
    tomato = get_tomato_by_id(db, tomato_id)
    if not tomato:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="专注任务不存在")
    _require_tomato_owner(db, tomato, current_user.id)
    return tomato

@router.put("/{tomato_id}/stop", response_model=TomatoFocusResponse)
def stop_tomato(tomato_id: int, status: int = 2, current_user = Depends(get_current_parent_user), 
                db: Session = Depends(get_db)):
    tomato = get_tomato_by_id(db, tomato_id)
    if not tomato:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="专注任务不存在")
    stype, sid = _require_tomato_owner(db, tomato, current_user.id)

    if tomato.focus_status != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="任务已结束")

    # 星星只属于孩子；成年人自己/搭档的专注不产生家长积分
    score_change = 0.0
    child = None
    if stype == "child":
        child = get_child_by_id(db, sid)
        task = get_task_by_id(db, tomato.task_id) if tomato.task_id else None
        if status == 2 and task:
            score_change = float(task.reward_score or 0)
        elif status == 4 and task:
            score_change = -float(task.penalty_score or 0)

    balance_before = float(child.available_score or 0) if child else 0.0
    updated_tomato = stop_tomato_focus(db, tomato_id, status)

    if score_change != 0 and child:
        update_child_score(db, sid, score_change)
        create_score_flow(
            db, sid, balance_before, score_change,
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
    _require_tomato_owner(db, tomato, current_user.id)

    if tomato.focus_status != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="任务已结束")
    
    stop_tomato_focus(db, stop_data.tomato_id, 3)
    
    return {"message": "远程终止成功", "tomato_id": stop_data.tomato_id}
