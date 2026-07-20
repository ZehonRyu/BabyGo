from datetime import datetime, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.db.session import get_db
from app.middleware.auth import get_current_admin_user
from app.models.user import ParentUser
from app.models.child import ChildInfo
from app.models.task import TaskConfig, DailyCheckRecord
from app.models.tomato import TomatoFocusRecord
from app.models.reward import RewardConfig, RewardExchange
from app.models.promise import PromiseRecord

router = APIRouter(prefix="/api/admin", tags=["admin"])


@router.get("/dashboard")
def get_dashboard(current_user=Depends(get_current_admin_user), db: Session = Depends(get_db)):
    today = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    week_ago = today - timedelta(days=6)

    checks = (
        db.query(func.date(DailyCheckRecord.check_time), func.count(DailyCheckRecord.id))
        .filter(DailyCheckRecord.check_time >= week_ago)
        .group_by(func.date(DailyCheckRecord.check_time))
        .all()
    )
    check_by_day = {str(d): c for d, c in checks}
    week_labels = []
    week_values = []
    for i in range(7):
        day = week_ago + timedelta(days=i)
        key = day.strftime("%Y-%m-%d")
        week_labels.append(["周一", "周二", "周三", "周四", "周五", "周六", "周日"][day.weekday()])
        week_values.append(check_by_day.get(key, 0))

    type_rows = (
        db.query(DailyCheckRecord.check_type, func.count(DailyCheckRecord.id))
        .group_by(DailyCheckRecord.check_type)
        .all()
    )
    type_name_map = {
        "homework": "作业专注",
        "snack": "零食记录",
        "mood": "情绪打卡",
        "companion": "亲子陪伴",
    }
    check_type_dist = [
        {"name": type_name_map.get(t, t or "其他"), "value": c}
        for t, c in type_rows
    ]

    return {
        "userCount": db.query(func.count(ParentUser.id)).scalar() or 0,
        "childCount": db.query(func.count(ChildInfo.id)).scalar() or 0,
        "taskCount": db.query(func.count(TaskConfig.id)).scalar() or 0,
        "tomatoCount": db.query(func.count(TomatoFocusRecord.id)).scalar() or 0,
        "checkCount": db.query(func.count(DailyCheckRecord.id)).scalar() or 0,
        "rewardCount": db.query(func.count(RewardConfig.id)).scalar() or 0,
        "exchangePending": db.query(func.count(RewardExchange.id))
            .filter(RewardExchange.status == 1).scalar() or 0,
        "promiseCount": db.query(func.count(PromiseRecord.id)).scalar() or 0,
        "weekCheckLabels": week_labels,
        "weekCheckValues": week_values,
        "checkTypeDist": check_type_dist,
    }


@router.get("/users")
def list_users(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    keyword: str = Query(None),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    q = db.query(ParentUser)
    if keyword:
        like = f"%{keyword}%"
        q = q.filter((ParentUser.phone.like(like)) | (ParentUser.nickname.like(like)))
    total = q.count()
    rows = (
        q.order_by(ParentUser.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return {
        "total": total,
        "items": [
            {
                "id": u.id,
                "phone": u.phone,
                "nickname": u.nickname,
                "avatar_url": u.avatar_url,
                "is_admin": bool(u.is_admin),
                "status": bool(u.status),
                "created_at": u.created_at,
                "last_login_at": u.last_login_at,
            }
            for u in rows
        ],
    }


@router.put("/users/{user_id}/status")
def update_user_status(
    user_id: int,
    enabled: bool = True,
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    user = db.query(ParentUser).filter(ParentUser.id == user_id).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="用户不存在")
    if user.id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="不能禁用自己")
    user.status = enabled
    db.commit()
    return {"message": "更新成功", "id": user_id, "status": enabled}


@router.get("/children")
def list_all_children(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(ChildInfo.id)).scalar() or 0
    rows = (
        db.query(ChildInfo, ParentUser.nickname, ParentUser.phone)
        .outerjoin(ParentUser, ChildInfo.parent_id == ParentUser.id)
        .order_by(ChildInfo.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    items = []
    for child, parent_name, parent_phone in rows:
        items.append({
            "id": child.id,
            "name": child.name,
            "age": child.age,
            "gender": getattr(child, "gender", None),
            "available_score": float(child.available_score or 0),
            "total_score": float(getattr(child, "total_score", None) or child.available_score or 0),
            "status": bool(getattr(child, "status", True)),
            "parent_id": child.parent_id,
            "parent_name": parent_name,
            "parent_phone": parent_phone,
            "created_at": child.created_at,
        })
    return {"total": total, "items": items}


@router.get("/tasks")
def list_all_tasks(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(TaskConfig.id)).scalar() or 0
    rows = (
        db.query(TaskConfig)
        .order_by(TaskConfig.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return {
        "total": total,
        "items": [
            {
                "id": t.id,
                "parent_id": t.parent_id,
                "child_id": t.child_id,
                "task_name": t.task_name,
                "task_type": t.task_type,
                "cycle_type": t.cycle_type,
                "reward_score": float(t.reward_score or 0),
                "penalty_score": float(t.penalty_score or 0),
                "is_active": bool(t.is_active),
                "created_at": t.created_at,
            }
            for t in rows
        ],
    }


@router.get("/checks")
def list_all_checks(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(DailyCheckRecord.id)).scalar() or 0
    rows = (
        db.query(DailyCheckRecord)
        .order_by(DailyCheckRecord.check_time.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return {
        "total": total,
        "items": [
            {
                "id": r.id,
                "child_id": r.child_id,
                "check_type": r.check_type,
                "content": r.content,
                "check_time": r.check_time,
                "score_change": float(r.score_change or 0),
                "review_status": int(getattr(r, "review_status", 0) or 0),
                "pending_score": float(getattr(r, "pending_score", 0) or 0),
                "parent_comment": getattr(r, "parent_comment", None),
            }
            for r in rows
        ],
    }


@router.get("/content-review")
def content_review_queue(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    """运营内容巡检：近期含备注的打卡、承诺书正文"""
    offset = (page - 1) * page_size
    checks = (
        db.query(DailyCheckRecord)
        .filter(DailyCheckRecord.content.isnot(None), DailyCheckRecord.content != "")
        .order_by(DailyCheckRecord.check_time.desc())
        .offset(offset)
        .limit(page_size)
        .all()
    )
    promises = (
        db.query(PromiseRecord)
        .order_by(PromiseRecord.id.desc())
        .limit(page_size)
        .all()
    )
    return {
        "checks": [
            {
                "id": r.id,
                "child_id": r.child_id,
                "check_type": r.check_type,
                "content": r.content,
                "check_time": r.check_time,
                "review_status": int(getattr(r, "review_status", 0) or 0),
            }
            for r in checks
        ],
        "promises": [
            {
                "id": p.id,
                "parent_id": p.parent_id,
                "child_id": p.child_id,
                "title": p.title,
                "content": (p.content or "")[:200],
                "status": p.status,
                "kid_accepted": bool(getattr(p, "kid_accepted", False)),
                "created_at": p.created_at,
            }
            for p in promises
        ],
    }


@router.delete("/checks/{record_id}")
def admin_delete_check(
    record_id: int,
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    row = db.query(DailyCheckRecord).filter(DailyCheckRecord.id == record_id).first()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="记录不存在")
    db.delete(row)
    db.commit()
    return {"message": "已删除"}


@router.delete("/promises/{promise_id}")
def admin_delete_promise(
    promise_id: int,
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    row = db.query(PromiseRecord).filter(PromiseRecord.id == promise_id).first()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="承诺书不存在")
    db.delete(row)
    db.commit()
    return {"message": "已删除"}


@router.get("/tomatoes")
def list_all_tomatoes(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(TomatoFocusRecord.id)).scalar() or 0
    rows = (
        db.query(TomatoFocusRecord)
        .order_by(TomatoFocusRecord.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    items = []
    for t in rows:
        duration = None
        if t.start_time is not None and t.plan_end_time is not None:
            duration = int((t.plan_end_time - t.start_time).total_seconds() // 60)
        items.append({
            "id": t.id,
            "child_id": t.child_id,
            "task_id": t.task_id,
            "plan_duration_minutes": duration,
            "focus_status": t.focus_status,
            "device_type": t.device_type,
            "start_time": t.start_time,
            "plan_end_time": t.plan_end_time,
        })
    return {"total": total, "items": items}


@router.get("/rewards")
def list_all_rewards(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(RewardConfig.id)).scalar() or 0
    rows = (
        db.query(RewardConfig)
        .order_by(RewardConfig.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return {
        "total": total,
        "items": [
            {
                "id": r.id,
                "parent_id": r.parent_id,
                "reward_name": r.reward_name,
                "required_score": float(r.required_score or 0),
                "description": r.description,
                "is_active": bool(r.is_active),
                "created_at": r.created_at,
            }
            for r in rows
        ],
    }


@router.get("/promises")
def list_all_promises(
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),
    current_user=Depends(get_current_admin_user),
    db: Session = Depends(get_db),
):
    total = db.query(func.count(PromiseRecord.id)).scalar() or 0
    rows = (
        db.query(PromiseRecord)
        .order_by(PromiseRecord.id.desc())
        .offset((page - 1) * page_size)
        .limit(page_size)
        .all()
    )
    return {
        "total": total,
        "items": [
            {
                "id": p.id,
                "parent_id": p.parent_id,
                "child_id": p.child_id,
                "title": p.title,
                "content": p.content,
                "status": p.status,
                "kid_accepted": bool(getattr(p, "kid_accepted", False)),
                "created_at": p.created_at,
            }
            for p in rows
        ],
    }
