"""Family supervise: today overview, pending reviews, score adjust."""
import json
from datetime import datetime, timedelta
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, Request, status
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import func

from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session
from app.services.assistant_policy import KID_SCORE_ADJUST_DETAIL, PARENT_ONLY_DETAIL
from app.crud.child import get_child_by_id, get_children_by_parent
from app.crud.habit import build_today_plan
from app.crud.reward import create_score_flow, update_child_score
from app.models.task import DailyCheckRecord
from app.models.promise import PromiseRecord
from app.models.reward import RewardExchange
from app.schemas.task import DailyCheckRecordResponse

router = APIRouter(prefix="/api/family", tags=["family"])


async def _require_score_adjust_parent(request: Request):
    return await require_parent_session(request, detail=KID_SCORE_ADJUST_DETAIL)


async def _require_review_parent(request: Request):
    return await require_parent_session(request, detail=PARENT_ONLY_DETAIL)


TYPE_LABELS = {
    "homework": "作业专注",
    "snack": "零食记录",
    "mood": "情绪打卡",
    "companion": "亲子陪伴",
}


class ScoreAdjustRequest(BaseModel):
    child_id: int
    delta: float = Field(..., description="正数加星，负数扣星")
    reason: str = Field(..., min_length=1, max_length=100)


class ReviewRequest(BaseModel):
    action: str = Field(..., description="approve | reject")
    comment: Optional[str] = Field(None, max_length=255)
    score_override: Optional[float] = Field(None, ge=0, le=100)


@router.get("/home-summary")
def home_summary(current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """家长首页角标：待审打卡、待兑现兑换、未确认承诺、今日打卡数"""
    children = get_children_by_parent(db, current_user.id)
    child_ids = [c.id for c in children]
    if not child_ids:
        return {
            "pending_reviews": 0,
            "pending_exchanges": 0,
            "unaccepted_promises": 0,
            "today_checks": 0,
            "children_count": 0,
            "announcement": "",
        }

    today_start = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    today_end = today_start + timedelta(days=1)

    pending_reviews = (
        db.query(func.count(DailyCheckRecord.id))
        .filter(
            DailyCheckRecord.child_id.in_(child_ids),
            DailyCheckRecord.review_status == 1,
        )
        .scalar()
        or 0
    )
    pending_exchanges = (
        db.query(func.count(RewardExchange.id))
        .filter(
            RewardExchange.child_id.in_(child_ids),
            RewardExchange.status == 1,
        )
        .scalar()
        or 0
    )
    unaccepted_promises = (
        db.query(func.count(PromiseRecord.id))
        .filter(
            PromiseRecord.child_id.in_(child_ids),
            PromiseRecord.status == 1,
            PromiseRecord.kid_accepted == False,  # noqa: E712
        )
        .scalar()
        or 0
    )
    today_checks = (
        db.query(func.count(DailyCheckRecord.id))
        .filter(
            DailyCheckRecord.child_id.in_(child_ids),
            DailyCheckRecord.check_time >= today_start,
            DailyCheckRecord.check_time < today_end,
            DailyCheckRecord.review_status.in_([0, 1, 2]),
        )
        .scalar()
        or 0
    )

    from app.crud.habit import get_system_value

    return {
        "pending_reviews": int(pending_reviews),
        "pending_exchanges": int(pending_exchanges),
        "unaccepted_promises": int(unaccepted_promises),
        "today_checks": int(today_checks),
        "children_count": len(children),
        "announcement": get_system_value(db, "platform_announcement", ""),
    }


@router.get("/today-supervise")
def today_supervise(current_user=Depends(get_current_parent_user), db: Session = Depends(get_db)):
    """今日家庭督导看板：每个孩子进度 + 待审列表"""
    children = get_children_by_parent(db, current_user.id)
    today_start = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
    today_end = today_start + timedelta(days=1)
    boards = []
    for child in children:
        plan = build_today_plan(db, child.id, current_user.id)
        pending = (
            db.query(DailyCheckRecord)
            .filter(
                DailyCheckRecord.child_id == child.id,
                DailyCheckRecord.review_status == 1,
            )
            .order_by(DailyCheckRecord.check_time.desc())
            .all()
        )
        today_records = (
            db.query(DailyCheckRecord)
            .filter(
                DailyCheckRecord.child_id == child.id,
                DailyCheckRecord.check_time >= today_start,
                DailyCheckRecord.check_time < today_end,
            )
            .order_by(DailyCheckRecord.check_time.desc())
            .limit(10)
            .all()
        )
        boards.append({
            "child": {
                "id": child.id,
                "name": child.name,
                "age": child.age,
                "gender": getattr(child, "gender", None),
                "available_score": float(child.available_score or 0),
                "total_score": float(child.total_score or 0),
                "avatar_url": child.avatar_url,
            },
            "plan": plan,
            "pending_count": len(pending),
            "pending": [_record_brief(r) for r in pending],
            "today_records": [_record_brief(r) for r in today_records],
        })
    return {"boards": boards, "date": today_start.strftime("%Y-%m-%d")}


def _record_brief(r: DailyCheckRecord) -> dict:
    return {
        "id": r.id,
        "child_id": r.child_id,
        "check_type": r.check_type,
        "check_type_label": TYPE_LABELS.get(r.check_type, r.check_type),
        "content": r.content,
        "check_time": r.check_time,
        "score_change": float(r.score_change or 0),
        "pending_score": float(getattr(r, "pending_score", 0) or 0),
        "review_status": int(getattr(r, "review_status", 0) or 0),
        "parent_comment": getattr(r, "parent_comment", None),
        # 证据打卡字段：老记录为空 / none，前端据此显示 AI 判定
        "check_kind": getattr(r, "check_type", ""),
        "evidence_kind": getattr(r, "evidence_kind", None),
        "image_urls": (json.loads(r.image_urls) if getattr(r, "image_urls", None) else []),
        "ai_status": getattr(r, "ai_status", None) or "none",
        "ai_reason": getattr(r, "ai_reason", None),
        "ai_confidence": float(getattr(r, "ai_confidence", 0) or 0),
        "reward_kind": getattr(r, "reward_kind", None) or "none",
        "auto_reward": bool(getattr(r, "auto_reward", False)),
        "promise_text": getattr(r, "promise_text", None),
    }


@router.get("/pending-checks", response_model=list[DailyCheckRecordResponse])
def list_pending_checks(
    child_id: Optional[int] = None,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    children = get_children_by_parent(db, current_user.id)
    child_ids = [c.id for c in children]
    if child_id is not None:
        if child_id not in child_ids:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
        child_ids = [child_id]
    if not child_ids:
        return []
    return (
        db.query(DailyCheckRecord)
        .filter(
            DailyCheckRecord.child_id.in_(child_ids),
            DailyCheckRecord.review_status == 1,
        )
        .order_by(DailyCheckRecord.check_time.desc())
        .all()
    )


@router.post("/check/{record_id}/review", response_model=DailyCheckRecordResponse)
def review_check(
    record_id: int,
    body: ReviewRequest,
    current_user=Depends(_require_review_parent),
    db: Session = Depends(get_db),
):
    record = db.query(DailyCheckRecord).filter(DailyCheckRecord.id == record_id).first()
    if not record:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="打卡记录不存在")
    child = get_child_by_id(db, record.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="打卡记录不存在")
    if int(getattr(record, "review_status", 0) or 0) != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="该记录无需审核或已处理")

    action = (body.action or "").lower().strip()
    if action not in ("approve", "reject"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="action 须为 approve 或 reject")

    record.parent_comment = (body.comment or "").strip() or None

    if action == "reject":
        record.review_status = 3
        record.pending_score = 0
        record.score_change = 0
        db.commit()
        db.refresh(record)
        return record

    # approve
    award = float(body.score_override) if body.score_override is not None else float(record.pending_score or 0)
    balance_before = float(child.available_score or 0)
    record.score_change = award
    record.pending_score = 0
    record.review_status = 2
    db.commit()
    db.refresh(record)
    if award > 0:
        update_child_score(db, child.id, award)
        create_score_flow(
            db, child.id, balance_before, award,
            "reward", "check_review", record.id,
            f"审核通过打卡({record.check_type})",
        )
    return record


@router.post("/score-adjust")
def score_adjust(
    body: ScoreAdjustRequest,
    current_user=Depends(_require_score_adjust_parent),
    db: Session = Depends(get_db),
):
    child = get_child_by_id(db, body.child_id)
    if not child or child.parent_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="儿童不存在")
    delta = float(body.delta)
    if delta == 0:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="调整值不能为 0")

    balance_before = float(child.available_score or 0)
    new_available = balance_before + delta
    if new_available < 0:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="可用星星不足，无法扣减")

    update_child_score(db, child.id, delta)
    flow_type = "reward" if delta > 0 else "penalty"
    create_score_flow(
        db, child.id, balance_before, delta,
        flow_type, "parent_adjust", None,
        f"家长调整：{body.reason}",
    )
    db.refresh(child)
    return {
        "child_id": child.id,
        "delta": delta,
        "available_score": float(child.available_score or 0),
        "total_score": float(child.total_score or 0),
        "reason": body.reason,
    }
