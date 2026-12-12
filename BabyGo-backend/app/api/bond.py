import json
from datetime import datetime, timedelta
from fastapi import APIRouter, Depends, HTTPException, Request, status
from sqlalchemy.orm import Session

from app.schemas.bond import (
    BondCreate, BondResponse, BondView, CommitmentCreate, CommitmentResponse,
    CreditGrant, CreditAccountResponse, CreditFlowResponse,
    BondEventCreate, BondEventResponse, RedemptionCreate, RedemptionReview, RedemptionResponse,
    InviteChildRequest, InviteJoinRequest, StarPair,
    CommitmentRenew, JournalResponse, JournalNote, DeviceHeartbeat,
)
from app.crud.bond import (
    create_bond, get_bond, is_bond_member, is_bond_owner, is_bond_guardian,
    is_bond_participant, get_member, accept_bond, reject_bond, member_user_ids,
    list_bonds_for_user, peer_info, delete_bond, create_commitment, accept_commitment,
    end_commitment, list_commitments, get_commitment, get_account, adjust_credit, list_flows,
    add_event, list_events, create_redemption, review_redemption, list_redemptions,
    create_invite, redeem_invite, guardian_ids, MAX_GUARDIANS_PER_BOND, INVITE_TTL_MINUTES,
    PEER_BOND_TYPES,
    settle_commitment, renew_commitment, list_journal, get_journal, set_journal_note,
    create_device_code, device_status, touch_bond_device, location_sharing_on,
    clear_device_location, DEVICE_CODE_TTL_MINUTES,
    actor_of, peer_actor_of, today_checks, check_commitment, uncheck_commitment,
    request_end_commitment, cancel_end_request, star_pair,
)
from app.crud.user import get_user_by_phone
from app.models.bond import Bond, BondMember, Commitment
from app.models.user import ParentUser
from app.db.session import get_db
from app.middleware.auth import (
    get_current_parent_user, require_parent_session, require_guardian,
    get_request_role, get_request_child_id,
)
from app.services.push import notify_bond_members, notify_system_bond_members

router = APIRouter(prefix="/api/bond", tags=["bond"])

# 需要系统级推送的异常/关键事件（App 被杀后仍能到达）
_SYSTEM_EVENTS = {"revoke", "service_off", "uninstall", "breach", "logout", "commitment_set",
                  "redemption_reviewed", "location_on", "location_off"}
# 中文文案，只描述状态，不含应用明细
_EVENT_MESSAGE = {
    "revoke": "对方解除了本机限制，请留意承诺状态",
    "service_off": "对方守护服务已停止，请留意承诺状态",
    "uninstall": "检测到对方可能卸载/长期离线",
    "breach": "对方承诺中断",
    "logout": "对方已登出",
    "commitment_set": "收到新的自律约定，请确认",
    "redemption_reviewed": "兑换申请已被处理",
    "bond_accepted": "对方已同意，这份约定开始生效",
    "location_on": "这一期开启了位置共享",
    "location_off": "这一期关闭了位置共享",
}


def _push(db: Session, bond, event_type: str, **extra):
    """推送状态证据：只有类型与时间，不含应用明细。前台走 WebSocket，后台走系统推送。"""
    payload = {
        "type": "bond_event",
        "event_type": event_type,
        "bond_id": bond.id,
        "at": datetime.utcnow().isoformat(),
    }
    payload.update(extra)
    notify_bond_members(db, bond, payload)
    if event_type in _SYSTEM_EVENTS:
        sys_payload = dict(payload)
        sys_payload["message"] = _EVENT_MESSAGE.get(event_type, "自律动态更新")
        notify_system_bond_members(db, bond, sys_payload)


def _require_member(db: Session, bond_id: int, user_id: int, request: Request = None):
    bond = get_bond(db, bond_id)
    if not is_bond_member(db, bond, user_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="关系不存在")
    # 儿童会话只能访问自己所属的那条家庭关系：看不到家长的情侣关系、对方昵称与流水
    if request is not None and get_request_role(request) == "kid":
        kid_scope = get_request_child_id(request)
        if kid_scope is not None:
            allowed = bond.subject_type == "child" and bond.subject_id == kid_scope
        else:
            # 独立孩子账号：没有孩子档案，被监督方就是账号本身
            allowed = bond.subject_type == "user" and bond.subject_id == user_id
        if not allowed:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="关系不存在")
    return bond


# ---------- 关系 ----------

@router.post("", response_model=BondResponse)
def bind(
    data: BondCreate,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    if data.bond_type in PEER_BOND_TYPES and data.subject_type == "user" and data.subject_id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="不能和自己绑定")
    # 对等关系要核对对方账号存在，避免拿任意 id 建一段空关系
    if data.bond_type in PEER_BOND_TYPES:
        from app.crud.user import get_user_by_id
        target = get_user_by_id(db, data.subject_id)
        if not target or not getattr(target, "status", True):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="未找到该用户")
    # 家庭 + 独立账号：必须由对方用邀请码确认，不能凭手机号直接绑定
    if data.bond_type == "family" and data.subject_type == "user":
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="家庭关系需要先生成邀请码，由对方在自己的账号上确认",
        )
    if data.bond_type == "family" and data.subject_type == "child":
        from app.crud.child import get_child_by_id
        child = get_child_by_id(db, data.subject_id)
        if not child or child.parent_id != current_user.id:
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="孩子不存在")
        existing = db.query(Bond).filter(
            Bond.owner_id == current_user.id,
            Bond.kind == "guardian",
            Bond.subject_type == "child",
            Bond.subject_id == data.subject_id,
            Bond.status == True,
        ).first()
        if existing:
            return existing
    return create_bond(db, current_user.id, data)


@router.post("/{bond_id}/accept", response_model=BondResponse)
def accept_bond_link(
    bond_id: int,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    """对方确认：对等关系建好后必须由被邀请的一方点同意才生效。"""
    bond = accept_bond(db, bond_id, current_user.id)
    if not bond:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有待确认的约定")
    _push(db, bond, "bond_accepted")
    return bond


@router.post("/{bond_id}/reject", response_model=dict)
def reject_bond_link(
    bond_id: int,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    """对方拒绝：关系不建立，双方都从列表里消失。"""
    bond = reject_bond(db, bond_id, current_user.id)
    if not bond:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="没有待确认的约定")
    return {"ok": True}


# ---------- 邀请码：共同监督者 / 孩子独立账号 ----------

@router.post("/{bond_id}/invite", response_model=dict)
def invite_guardian(
    bond_id: int,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """家庭关系里邀请第二位监督者（比如另一位家长）。"""
    bond = get_bond(db, bond_id)
    if not bond or not bond.status:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="关系不存在")
    if not is_bond_owner(db, bond, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有约定的一方可以邀请")
    if bond.kind != "guardian":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="只有家庭关系可以再加一位家人")
    try:
        _invite, code = create_invite(db, "guardian", current_user.id, bond=bond)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
    return {
        "code": code,
        "expires_in": INVITE_TTL_MINUTES * 60,
        "guardians": len(guardian_ids(db, bond)),
        "max_guardians": MAX_GUARDIANS_PER_BOND,
    }


@router.post("/invite-child", response_model=dict)
def invite_child(
    data: InviteChildRequest,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """邀请孩子用自己的手机号账号加入，作为被监督方。"""
    target = get_user_by_phone(db, data.phone)
    if not target or not getattr(target, "status", True):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="未找到该账号")
    if target.id == current_user.id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="不能邀请自己")
    _invite, code = create_invite(db, "subject", current_user.id, target_user_id=target.id)
    return {"code": code, "expires_in": INVITE_TTL_MINUTES * 60}


@router.post("/join", response_model=dict)
def join_by_invite(
    data: InviteJoinRequest,
    current_user=Depends(require_parent_session),
    db: Session = Depends(get_db),
):
    """兑换邀请码：加入成为共同监督者，或作为被监督方建立家庭关系。

    孩子用自己手机号加入后，账号立刻变成「仅被监督」，旧令牌全部失效。
    所以这里直接把新的孩子会话发回去，否则孩子会卡在一个已经作废的登录态上。
    """
    try:
        invite = redeem_invite(db, data.code, current_user)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
    if invite.kind != "subject":
        return {"ok": True, "kind": invite.kind}
    from app.api.user import _issue_tokens
    from app.crud.user import get_user_by_id

    user = get_user_by_id(db, current_user.id)
    payload = _issue_tokens(user, db, role="kid")
    payload["kind"] = invite.kind
    return payload


@router.get("/mine", response_model=list[BondView])
def my_bonds(
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bonds = list_bonds_for_user(db, current_user.id)
    # 儿童会话只看自己那条家庭关系
    if get_request_role(request) == "kid":
        kid_scope = get_request_child_id(request)
        if kid_scope is not None:
            bonds = [b for b in bonds if b.subject_type == "child" and b.subject_id == kid_scope]
        else:
            bonds = [b for b in bonds if b.subject_type == "user" and b.subject_id == current_user.id]
    result = []
    for bond in bonds:
        name, peer_id, role = peer_info(db, bond, current_user.id)
        m = get_member(db, bond.id, current_user.id)
        # 「一起」页要认出人：大人带手机号后四位，孩子档案标成孩子
        peer_phone = None
        peer_type = "child" if bond.subject_type == "child" else "user"
        if peer_type == "user":
            peer = db.query(ParentUser).filter(ParentUser.id == peer_id).first()
            peer_phone = peer.phone if peer else None
        result.append(BondView(
            bond=BondResponse.model_validate(bond),
            peer_name=name, peer_id=peer_id, role=role,
            state=bond.state or "active",
            awaiting_me=bool(m and m.state == "pending"),
            peer_phone=peer_phone, peer_type=peer_type,
        ))
    return result


@router.delete("/{bond_id}", response_model=dict)
def unbind(
    bond_id: int,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    if not delete_bond(db, bond_id, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权解绑")
    # 被监督账号解绑后恢复普通账号能力（还有别的家庭关系管着他就不恢复）
    bond = get_bond(db, bond_id)
    if bond and bond.kind == "guardian" and bond.subject_type == "user":
        remains = db.query(Bond).join(
            BondMember, BondMember.bond_id == Bond.id
        ).filter(
            Bond.kind == "guardian",
            BondMember.user_id == bond.subject_id,
            BondMember.role == "ward",
            BondMember.state == "active",
            Bond.status == True,
        ).count()
        if remains == 0:
            from app.crud.user import get_user_by_id
            subject = get_user_by_id(db, bond.subject_id)
            if subject:
                subject.supervised_only = False
                db.commit()
    return {"ok": True}


# ---------- 承诺 ----------

@router.post("/{bond_id}/commitment", response_model=CommitmentResponse)
def set_commitment(
    bond_id: int,
    data: CommitmentCreate,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bond = _require_member(db, bond_id, current_user.id, request)
    mode = (data.mode or "supervise").lower()
    # 共同约定与「我的约定」是两个人的事，任一方都能提；旧的监督型仍然只有定规则的一方
    # 能设，孩子的设备管控规则不能被执行端自己改。
    if mode == "supervise" and not is_bond_owner(db, bond, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有监督方可设定约定")
    # 强制以路径参数为准，忽略 body 里可能的伪造 bond_id
    data.bond_id = bond_id
    was_sharing = location_sharing_on(db, bond.id)
    result = create_commitment(db, current_user.id, data)
    _push(db, bond, "commitment_set", commitment_id=result.id, title=result.title)
    # 位置共享是「降低透明度」的开关：开和关都必须让对方知道
    if bool(result.share_location) != was_sharing:
        _push(db, bond, "location_on" if result.share_location else "location_off",
              commitment_id=result.id)
    return _commitment_view(db, result, current_user.id, get_request_child_id(request))


def _commitment_view(db: Session, c: Commitment, user_id: int,
                     child_id: int = None) -> CommitmentResponse:
    """把「今天谁点亮了」算好再给前端，页面不用自己数。

    共同约定两个人各占半边：my_checked / peer_checked 两个布尔就够画两颗心。
    """
    bond = get_bond(db, c.bond_id)
    view = CommitmentResponse.model_validate(c)
    actor = actor_of(bond, user_id, child_id) if bond else f"user:{user_id}"
    actors = [r.actor for r in today_checks(db, c.id)]
    peers = peer_actor_of(db, bond, actor) if bond else []
    view.my_actor = actor
    view.my_checked = actor in actors
    view.peer_actor = peers[0] if peers else None
    view.peer_checked = any(a in actors for a in peers)
    view.today_checks = len(actors)
    return view


@router.get("/{bond_id}/commitments", response_model=list[CommitmentResponse])
def commitments(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bond = _require_member(db, bond_id, current_user.id, request)
    # 到期但没人打开过 App 的时候，结算不该丢——读的时候顺手补上。
    # 不引入定时任务，是因为这件事不需要精确到分钟，只需要「下次打开时结果是对的」。
    for c in list_commitments(db, bond_id):
        if c.status == "active" and c.period_end and c.period_end <= datetime.now():
            settle_commitment(db, c)
    child_id = get_request_child_id(request)
    return [_commitment_view(db, c, current_user.id, child_id)
            for c in list_commitments(db, bond_id)]


@router.post("/commitment/{commitment_id}/check", response_model=CommitmentResponse)
def check(
    commitment_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """今天这件事我做到了。共同约定只点亮我这半边，等对方也点亮才算一起做完。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    bond = _require_member(db, c.bond_id, current_user.id, request)
    if c.status in ("ended", "rejected"):
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="这条约定已经结束了")
    child_id = get_request_child_id(request)
    actor = actor_of(bond, current_user.id, child_id)
    name = current_user.nickname or "我"
    check_commitment(db, c, actor, name)
    fresh = get_commitment(db, commitment_id)
    return _commitment_view(db, fresh, current_user.id, child_id)


@router.delete("/commitment/{commitment_id}/check", response_model=CommitmentResponse)
def uncheck(
    commitment_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """点错了就撤回来，星星和事件一起退回。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    bond = _require_member(db, c.bond_id, current_user.id, request)
    child_id = get_request_child_id(request)
    uncheck_commitment(db, c, actor_of(bond, current_user.id, child_id))
    return _commitment_view(db, get_commitment(db, commitment_id), current_user.id, child_id)


@router.post("/commitment/{commitment_id}/end-request", response_model=CommitmentResponse)
def end_request(
    commitment_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """解除约定。共同约定要点两次：我提，对方点头；单人约定一次就结束。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    bond = _require_member(db, c.bond_id, current_user.id, request)
    two_person = (c.mode or "supervise") == "joint"
    result = request_end_commitment(db, c, current_user.id, two_person)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权结束该约定")
    if result.status == "ended" and result.share_location:
        clear_device_location(db, result.bond_id)
        _push(db, bond, "location_off", commitment_id=result.id)
    _push(db, bond, "commitment_ended" if result.status == "ended" else "commitment_end_requested",
          commitment_id=result.id, title=result.title)
    return _commitment_view(db, result, current_user.id, get_request_child_id(request))


@router.post("/commitment/{commitment_id}/end-cancel", response_model=CommitmentResponse)
def end_cancel(
    commitment_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """我提的解除，我想收回。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    _require_member(db, c.bond_id, current_user.id, request)
    result = cancel_end_request(db, c, current_user.id)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有提出方可以收回")
    return _commitment_view(db, result, current_user.id, get_request_child_id(request))


@router.get("/{bond_id}/stars", response_model=StarPair)
def stars(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """两个人各自的星星：一起自律页顶上那两枚。"""
    bond = _require_member(db, bond_id, current_user.id, request)
    return StarPair(**star_pair(db, bond, current_user.id))


@router.post("/commitment/{commitment_id}/settle", response_model=CommitmentResponse)
def settle(
    commitment_id: int,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """提前结算这一期。到期会自动结算，这里给「我觉得这期跑完了」留个手动口。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    bond = get_bond(db, c.bond_id)
    if not bond or not is_bond_guardian(db, bond, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权结算该约定")
    result = settle_commitment(db, c, force=True)
    if not result:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="这期已经结算过了")
    return result


@router.post("/commitment/{commitment_id}/renew", response_model=CommitmentResponse)
def renew(
    commitment_id: int,
    data: CommitmentRenew,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """续一期：内容照抄、重新确认、从今天起算。断签不算失败。"""
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    result = renew_commitment(db, c, current_user.id, data.period_days)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权续期")
    bond = get_bond(db, result.bond_id)
    if bond:
        _push(db, bond, "commitment_set", commitment_id=result.id, title=result.title)
    return result


# ---------- 记录册 ----------

@router.get("/{bond_id}/journal", response_model=list[JournalResponse])
def journal(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    _require_member(db, bond_id, current_user.id, request)
    return list_journal(db, bond_id)


@router.post("/journal/{journal_id}/note", response_model=JournalResponse)
def journal_note(
    journal_id: int,
    data: JournalNote,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    result = set_journal_note(db, journal_id, current_user.id, data.note)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="关系已结束，这一页只能看")
    return result


# ---------- 孩子设备 ----------

@router.post("/{bond_id}/device-code", response_model=dict)
def device_code(
    bond_id: int,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """生成 6 位设备码：在孩子的手机上输入即可进入小孩视图。"""
    bond = get_bond(db, bond_id)
    if not bond:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="关系不存在")
    try:
        _row, code = create_device_code(db, bond, current_user.id)
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=str(exc))
    return {"code": code, "expires_in": DEVICE_CODE_TTL_MINUTES * 60}


@router.get("/{bond_id}/device", response_model=dict)
def device(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """**被监督方**那台设备多久没连上、最后在哪。只给事实，不给结论。

    对等关系里 A、B 互为监督者，所以任一端都能看，看到的都是对方的；
    不对等关系只有监督者能看被监督方。
    系统分不出卸载、关机、没网、手机丢了，所以文案只能说「几天没连上」。
    """
    bond = _require_member(db, bond_id, current_user.id, request)
    kid_scope = get_request_child_id(request) if get_request_role(request) == "kid" else None
    return device_status(db, bond, current_user.id, kid_scope)


@router.post("/{bond_id}/device/heartbeat", response_model=dict)
def device_heartbeat(
    bond_id: int,
    data: DeviceHeartbeat,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """设备报个到：心跳更新最后连上，坐标只有约定里开了共享才写，只留最新一条。"""
    bond = _require_member(db, bond_id, current_user.id, request)
    kid_scope = get_request_child_id(request) if get_request_role(request) == "kid" else None
    # 孩子档案没有账号：用 token 里的 child_id 认人；其余情况按成员账号记
    member_id = None if kid_scope is not None else current_user.id
    return touch_bond_device(
        db, bond_id, member_user_id=member_id, child_id=kid_scope,
        lat=data.lat, lng=data.lng, text_addr=data.text,
        share_location=location_sharing_on(db, bond_id),
    )


@router.post("/commitment/{commitment_id}/accept", response_model=CommitmentResponse)
def accept(
    commitment_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    c = get_commitment(db, commitment_id)
    if not c:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="约定不存在")
    # 家庭关系里执行端是孩子档案时，靠这台手机的小孩会话带入 child_id
    result = accept_commitment(db, commitment_id, current_user.id, get_request_child_id(request))
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有对方本人能确认这条约定")
    bond = get_bond(db, result.bond_id)
    if bond:
        _push(db, bond, "commitment_accepted", commitment_id=result.id)
        if result.share_location:
            _push(db, bond, "location_on", commitment_id=result.id)
    return result


@router.post("/commitment/{commitment_id}/end", response_model=CommitmentResponse)
def end(
    commitment_id: int,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    c = get_commitment(db, commitment_id)
    was_sharing = bool(c and c.share_location and c.status == "active")
    result = end_commitment(db, commitment_id, current_user.id)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权结束该约定")
    if was_sharing:
        clear_device_location(db, result.bond_id)
        bond = get_bond(db, result.bond_id)
        if bond:
            _push(db, bond, "location_off", commitment_id=result.id)
    return result


# ---------- 时间币 ----------

@router.get("/{bond_id}/credit", response_model=CreditAccountResponse)
def credit(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bond = _require_member(db, bond_id, current_user.id, request)
    acc = get_account(db, bond)
    return CreditAccountResponse(
        subject_type=acc.subject_type, subject_id=acc.subject_id,
        balance=acc.balance, total_earned=acc.total_earned,
    )


@router.get("/{bond_id}/credit/flows", response_model=list[CreditFlowResponse])
def credit_flows(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bond = _require_member(db, bond_id, current_user.id, request)
    return list_flows(db, bond)


@router.post("/{bond_id}/credit/grant", response_model=CreditFlowResponse)
def grant(
    bond_id: int,
    data: CreditGrant,
    request: Request,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    """定规则的一端发时间币。对等关系两端都能发——这是「互相奖励」的基础。"""
    bond = _require_member(db, bond_id, current_user.id, request)
    if not is_bond_owner(db, bond, current_user.id):
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="只有定规则的一方可以发放")
    result = adjust_credit(
        db, bond, data.minutes,
        change_type="grant", description=data.description or "监督方奖励",
    )
    _push(db, bond, "credit_granted", minutes=data.minutes)
    return result


# ---------- 见证事件 ----------

@router.post("/{bond_id}/event", response_model=BondEventResponse, status_code=status.HTTP_201_CREATED)
def report_event(
    bond_id: int,
    data: BondEventCreate,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    """客户端上报本机状态证据；服务端校验事件类型与关系的匹配。"""
    bond = _require_member(db, bond_id, current_user.id, request)
    is_owner = is_bond_owner(db, bond, current_user.id)
    # 谁做的必须分得清：结算时要算「各方各做到几天」，共同奖励要双方都达标。
    # 孩子档案没有账号，所以按 child:<id> 记，而不是记成家长的账号。
    kid_scope = get_request_child_id(request) if get_request_role(request) == "kid" else None
    if kid_scope is not None:
        actor = f"child:{kid_scope}"
    elif bond.kind == "guardian" and is_owner:
        actor = f"guardian:{current_user.id}"
    else:
        actor = f"user:{current_user.id}"
    # 校验 detail_json 是合法 JSON
    try:
        json.loads(data.detail_json or "{}")
    except Exception:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="detail_json 格式错误")
    data.bond_id = bond_id
    if data.commitment_id is not None:
        c = get_commitment(db, data.commitment_id)
        if not c or c.bond_id != bond_id:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="约定不属于该关系")
    result = add_event(
        db, bond_id, data.event_type, actor_type=actor,
        detail_json=data.detail_json, commitment_id=data.commitment_id,
    )
    _push(db, bond, data.event_type, event_id=result.id, actor=actor)
    return result


@router.get("/{bond_id}/events", response_model=list[BondEventResponse])
def events(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    _require_member(db, bond_id, current_user.id, request)
    return list_events(db, bond_id)


# ---------- 兑换 ----------

@router.post("/{bond_id}/redeem", response_model=RedemptionResponse)
def redeem(
    bond_id: int,
    data: RedemptionCreate,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    bond = _require_member(db, bond_id, current_user.id, request)
    acc = get_account(db, bond)
    if (acc.balance or 0) < data.credit_amount:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="时间币不足")
    data.bond_id = bond_id
    return create_redemption(db, bond, current_user.id, data)


@router.get("/{bond_id}/redemptions", response_model=list[RedemptionResponse])
def redemptions(
    bond_id: int,
    request: Request,
    current_user=Depends(get_current_parent_user),
    db: Session = Depends(get_db),
):
    _require_member(db, bond_id, current_user.id, request)
    return list_redemptions(db, bond_id)


@router.post("/redeem/{redemption_id}/review", response_model=RedemptionResponse)
def review(
    redemption_id: int,
    data: RedemptionReview,
    current_user=Depends(require_guardian),
    db: Session = Depends(get_db),
):
    result = review_redemption(db, redemption_id, current_user.id, data.approve, data.remark)
    if not result:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="无权审批或该申请已处理")
    bond = get_bond(db, result.bond_id)
    if bond:
        _push(db, bond, "redemption_reviewed", redemption_id=result.id, status=result.status)
    return result
