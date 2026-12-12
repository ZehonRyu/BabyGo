"""证据打卡：照片/自拍 → AI 判定 → 监督者审核或授权自动发星。

硬边界：只发虚拟星；AI 不发时间币、不写目标签到。
目标进度仍只由番茄钟按分钟产生，证据打卡只挂证据和发放奖励。
"""
import json
from datetime import datetime
from typing import Optional

from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session

from app.core.config import settings
from app.crud.bond import (
    get_bond, get_commitment, is_bond_member, member_rows,
)
from app.crud.child import get_child_by_id
from app.crud.reward import create_score_flow, update_child_score
from app.crud.task import get_task_by_id
from app.db.session import get_db
from app.middleware.auth import get_current_parent_user, require_parent_session
from app.models.goal import Goal
from app.models.task import DailyCheckRecord, TaskConfig
from app.schemas.evidence import (
    EvidenceAutoRewardUpdate, EvidenceCheckCreate, EvidenceReview,
)
from app.services.evidence import judge_evidence
from app.utils.subject import resolve_subject

router = APIRouter(prefix="/api/evidence", tags=["evidence"])

BASE_STAR = 1.0  # 自由打卡的基础星，与已删除的四类配置无关


def _json_list(raw: Optional[str]) -> list:
    if not raw:
        return []
    try:
        obj = json.loads(raw)
        return obj if isinstance(obj, list) else []
    except Exception:
        return []


def _record_dict(record: DailyCheckRecord) -> dict:
    return {
        "id": record.id,
        "subject_type": record.subject_type,
        "subject_id": record.subject_id,
        "child_id": record.child_id,
        "task_id": record.task_id,
        "goal_id": record.goal_id,
        "commitment_id": record.commitment_id,
        "check_type": record.check_type,
        "evidence_kind": record.evidence_kind,
        "content": record.content,
        "image_urls": _json_list(record.image_urls),
        "promise_text": record.promise_text,
        "check_time": record.check_time.isoformat() if record.check_time else None,
        "score_change": float(record.score_change or 0),
        "pending_score": float(record.pending_score or 0),
        "review_status": int(record.review_status or 0),
        "supervisor_type": record.supervisor_type,
        "supervisor_id": record.supervisor_id,
        "ai_status": record.ai_status or "none",
        "ai_confidence": float(record.ai_confidence or 0),
        "ai_reason": record.ai_reason,
        "reward_kind": record.reward_kind or "none",
        "auto_reward": bool(record.auto_reward),
        "reviewer_id": record.reviewer_id,
        "reviewed_at": record.reviewed_at.isoformat() if record.reviewed_at else None,
        "parent_comment": record.parent_comment,
    }


def _award_child(db: Session, record: DailyCheckRecord, amount: float, description: str):
    """孩子主体沿用现有星星账户；成年人只把虚拟星记在证据记录上。"""
    amount = float(amount or 0)
    if record.subject_type != "child" or amount <= 0:
        return
    child = get_child_by_id(db, record.subject_id)
    if not child:
        return
    before = float(child.available_score or 0)
    update_child_score(db, child.id, amount)
    create_score_flow(
        db, child.id, before, amount,
        "reward", "evidence", record.id, description,
    )


def _get_goal(db: Session, current_user_id: int, goal_id: int):
    goal = db.query(Goal).filter(Goal.id == goal_id).first()
    if not goal:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="目标不存在")
    resolve_subject(db, current_user_id, goal.subject_type, goal.subject_id)
    return goal


def _first_task(db: Session, goal_id: int):
    return db.query(TaskConfig).filter(
        TaskConfig.goal_id == goal_id,
        TaskConfig.is_active == True,  # noqa: E712
    ).first()


def _commitment_supervisor(db: Session, commitment, current_user_id: int) -> Optional[int]:
    """关系约定里谁是审核方：被监督方看发起人，发起人看关系里的另一个人。"""
    members = [m.user_id for m in member_rows(db, commitment.bond_id) if m.user_id != current_user_id]
    if commitment.creator_id in members:
        return commitment.creator_id
    return members[0] if members else None


def _reward_from_rules(rules_json: Optional[str]) -> float:
    try:
        obj = json.loads(rules_json or "{}")
        return max(0.0, min(100.0, float(obj.get("reward_score", 0))))
    except Exception:
        return 0.0


@router.post("/check", response_model=dict)
async def create_evidence_check(
    data: EvidenceCheckCreate,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    stype, sid = resolve_subject(
        db, current_user.id, data.subject_type, data.subject_id, data.child_id,
    )

    goal = task = commitment = None
    if data.goal_id:
        goal = _get_goal(db, current_user.id, data.goal_id)
        if (goal.subject_type, goal.subject_id) != (stype, sid):
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="目标不属于这个主体")
    if data.task_id:
        task = get_task_by_id(db, data.task_id)
        if not task or task.parent_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="任务不存在")
        if not goal and task.goal_id:
            goal = _get_goal(db, current_user.id, task.goal_id)
    if data.commitment_id:
        commitment = get_commitment(db, data.commitment_id)
        bond = get_bond(db, commitment.bond_id) if commitment else None
        if not commitment or not bond or not is_bond_member(db, bond, current_user.id):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")

    if not goal and task:
        # 老任务还没升格成目标时，也允许留证据，但没有目标奖励口径
        pass

    promise_parts = []
    if goal:
        promise_parts.append(f"目标：{goal.title}")
        if goal.why:
            promise_parts.append(f"为什么：{goal.why}")
    if task:
        promise_parts.append(f"今天这件事：{task.task_name}")
    elif goal:
        first = _first_task(db, goal.id)
        if first:
            promise_parts.append(f"今天这件事：{first.task_name}")
    if commitment:
        promise_parts.append(f"关系约定：{commitment.title}")
        rules = _reward_from_rules(commitment.rules_json)
        if rules:
            promise_parts.append(f"约定奖励：{rules:g} 星")
    if not promise_parts:
        promise_parts.append("自由证据打卡：没有绑定具体承诺，AI 只按说明判断")
    promise_text = "；".join(promise_parts)[:1000]

    # 奖励口径：目标 > 任务 > 约定 > 自由基础星
    if goal:
        reward = float(goal.reward_score or 0)
    elif task:
        reward = float(task.reward_score or 0)
    elif commitment:
        reward = _reward_from_rules(commitment.rules_json)
    else:
        reward = BASE_STAR

    # 监督者：孩子看家长；关系约定看对方；自己且无约定就是 AI 自己判定
    if stype == "child":
        supervisor_type = "parent"
        supervisor_id = goal.owner_id if goal else current_user.id
        auto_allowed = bool(goal.ai_auto_reward) if goal else False
    elif commitment:
        supervisor_type = "peer"
        supervisor_id = _commitment_supervisor(db, commitment, current_user.id)
        auto_allowed = bool(commitment.ai_auto_reward)
    else:
        supervisor_type = "none"
        supervisor_id = None
        auto_allowed = True  # 自己用：AI 判定即结论

    verdict = await judge_evidence(promise_text, data.content or "", data.image_urls or [])
    confidence = float(verdict.get("confidence") or 0)
    allowed = (
        verdict.get("status") == "pass"
        and confidence >= settings.AI_EVIDENCE_AUTO_THRESHOLD
    )
    reason = str(verdict.get("reason") or "")
    if verdict.get("status") == "pass" and not allowed:
        reason = f"{reason}（置信度 {confidence:.2f} 不足，按不确定处理）" if reason else \
                 f"置信度 {confidence:.2f} 不足，按不确定处理"

    reward_kind = "child_star" if stype == "child" else "virtual_star"
    now = datetime.now()

    if not supervisor_id:
        if allowed:
            review_status, score_change, pending_score = 2, reward, 0.0
        else:
            review_status, score_change, pending_score = 3, 0.0, 0.0
    elif auto_allowed and allowed:
        review_status, score_change, pending_score = 2, reward, 0.0
    else:
        review_status, score_change, pending_score = 1, 0.0, (reward if allowed else 0.0)

    record = DailyCheckRecord(
        child_id=sid if stype == "child" else None,
        subject_type=stype,
        subject_id=sid,
        task_id=task.id if task else None,
        check_type="evidence",
        content=(data.content or "").strip()[:500] or None,
        image_urls=json.dumps(data.image_urls[:3], ensure_ascii=False) if data.image_urls else None,
        score_change=score_change,
        review_status=review_status,
        pending_score=pending_score,
        evidence_kind=data.evidence_kind,
        goal_id=goal.id if goal else None,
        commitment_id=commitment.id if commitment else None,
        promise_text=promise_text,
        supervisor_type=supervisor_type,
        supervisor_id=supervisor_id,
        ai_status=verdict.get("status") or "uncertain",
        ai_confidence=confidence,
        ai_reason=reason[:500],
        reward_kind=reward_kind,
        auto_reward=bool(auto_allowed and allowed and supervisor_id),
        reviewer_id=supervisor_id if (supervisor_id and auto_allowed and allowed) else None,
        reviewed_at=now if (supervisor_id and auto_allowed and allowed) else None,
        is_synced=True,
    )
    db.add(record)
    db.commit()
    db.refresh(record)

    if reward_kind == "child_star" and review_status == 2 and score_change > 0:
        _award_child(db, record, score_change, "证据打卡奖励（AI 判定）")

    return _record_dict(record)


@router.get("/pending", response_model=list[dict])
def list_pending_evidence(
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """监督者待审：只返回轮到当前账号审核的证据。"""
    rows = db.query(DailyCheckRecord).filter(
        DailyCheckRecord.check_type == "evidence",
        DailyCheckRecord.review_status == 1,
        DailyCheckRecord.supervisor_id == current_user.id,
    ).order_by(DailyCheckRecord.check_time.desc()).all()
    return [_record_dict(r) for r in rows]


@router.post("/{record_id}/review", response_model=dict)
def review_evidence(
    record_id: int,
    body: EvidenceReview,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    record = db.query(DailyCheckRecord).filter(
        DailyCheckRecord.id == record_id,
        DailyCheckRecord.check_type == "evidence",
    ).first()
    if not record:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="证据记录不存在")
    if record.supervisor_id != current_user.id:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="这条证据不由你审核")
    if int(record.review_status or 0) != 1:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="这条证据已经处理过了")

    action = (body.action or "").lower().strip()
    if action not in ("approve", "reject"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="action 须为 approve 或 reject")

    record.parent_comment = (body.comment or "").strip() or None
    record.reviewer_id = current_user.id
    record.reviewed_at = datetime.now()
    if action == "reject":
        record.review_status = 3
        record.score_change = 0.0
        record.pending_score = 0.0
    else:
        award = float(body.score_override) if body.score_override is not None else float(record.pending_score or 0)
        record.review_status = 2
        record.score_change = award
        record.pending_score = 0.0

    db.commit()
    db.refresh(record)
    if action == "approve" and record.score_change > 0:
        _award_child(db, record, record.score_change, "证据打卡审核奖励")
    return _record_dict(record)


@router.put("/auto-reward", response_model=dict)
def set_auto_reward(
    body: EvidenceAutoRewardUpdate,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    """监督者按目标 / 按约定授权 AI 自动发星。默认关，只覆盖虚拟奖励。"""
    enabled = bool(body.enabled)
    if body.target_type == "goal":
        target = db.query(Goal).filter(Goal.id == body.target_id).first()
        if not target or target.owner_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="目标不存在")
        target.ai_auto_reward = enabled
        label = target.title
    else:
        commitment = get_commitment(db, body.target_id)
        bond = get_bond(db, commitment.bond_id) if commitment else None
        if not commitment or not bond or not is_bond_member(db, bond, current_user.id):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
        # 对等关系两端都能定约定，也都能授权自己那一侧；家庭约定只有 guardian 能改
        if bond.kind == "guardian" and commitment.creator_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有约定的监督者能授权")
        commitment.ai_auto_reward = enabled
        label = commitment.title

    db.commit()
    return {
        "target_type": body.target_type,
        "target_id": body.target_id,
        "title": label,
        "ai_auto_reward": enabled,
    }
