import hashlib
import json
import secrets
from datetime import datetime, timedelta
from sqlalchemy.orm import Session
from sqlalchemy import or_, and_

from app.models.bond import (
    Bond, BondMember, Commitment, CommitmentCheck, TimeCreditAccount, TimeCreditFlow,
    BondEvent, Redemption, BondGuardian, BondInvite, BondJournal, DeviceCode, BondDevice,
)
from app.models.task import DailyCheckRecord
from app.models.user import ParentUser
from app.models.child import ChildInfo
from app.schemas.bond import (
    BondCreate, CommitmentCreate, CreditGrant, BondEventCreate, RedemptionCreate,
)

# 一段家庭关系最多两位定规则的成年人（爸爸 + 妈妈各一个账号）。
MAX_GUARDIANS_PER_BOND = 2
# 对等关系：两端权利完全相同（伴侣和朋友只是称谓差别）
PEER_BOND_TYPES = ("couple", "friend")
INVITE_TTL_MINUTES = 10
# 约定默认一期 7 天；一期做到一天给 10 分钟币；双方全期达标额外 20 分钟。
DEFAULT_PERIOD_DAYS = 7
MINUTES_PER_DONE_DAY = 10
PERIOD_BONUS_MINUTES = 20
DEVICE_CODE_TTL_MINUTES = 10
_INVITE_ALPHABET = "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"  # 去掉 0/O/1/I 等易混字符

_ACTIVE = "active"


# ---------- 成员 ----------

def member_rows(db: Session, bond_id: int, states=("active",)) -> list:
    return db.query(BondMember).filter(
        BondMember.bond_id == bond_id,
        BondMember.state.in_(states),
    ).order_by(BondMember.id).all()


def get_member(db: Session, bond_id: int, user_id: int) -> BondMember:
    return db.query(BondMember).filter(
        BondMember.bond_id == bond_id,
        BondMember.user_id == user_id,
    ).first()


def add_member(db: Session, bond_id: int, user_id: int, role: str,
               state: str = _ACTIVE, invited_by: int = None, commit: bool = True) -> BondMember:
    row = get_member(db, bond_id, user_id)
    if row:
        row.role = role
        row.state = state
        row.invited_by = invited_by or row.invited_by
    else:
        row = BondMember(bond_id=bond_id, user_id=user_id, role=role,
                         state=state, invited_by=invited_by)
        db.add(row)
    if commit:
        db.commit()
        db.refresh(row)
    return row


def member_user_ids(db: Session, bond: Bond) -> list:
    """关系里所有活跃账号 id，推送与通知的唯一来源。"""
    if not bond:
        return []
    return [m.user_id for m in member_rows(db, bond.id)]


def guardian_ids(db: Session, bond: Bond) -> list:
    """定规则那一端的账号 id（对等关系两端都算）。"""
    if not bond:
        return []
    rows = [m for m in member_rows(db, bond.id) if m.role in ("guardian", "peer")]
    return [m.user_id for m in rows]


def is_bond_guardian(db: Session, bond: Bond, user_id: int) -> bool:
    """是否是定规则的一端：家庭关系的 guardian、对等关系的任一端。"""
    if not bond or not bond.status or (bond.state or "active") != "active":
        return False
    m = get_member(db, bond.id, user_id)
    return bool(m and m.state == _ACTIVE and m.role in ("guardian", "peer"))


def is_bond_owner(db: Session, bond: Bond, user_id: int) -> bool:
    """兼容旧命名：语义是「能不能定规则/发币/批兑换」。

    对等关系两端都能，所以不再是「主从」意义上的 owner。
    """
    return is_bond_guardian(db, bond, user_id)


def is_bond_member(db: Session, bond: Bond, user_id: int) -> bool:
    """是否为该关系的活跃成员（含执行端账号）。"""
    if not bond or not bond.status:
        return False
    m = get_member(db, bond.id, user_id)
    return bool(m and m.state == _ACTIVE)


def is_bond_participant(db: Session, bond: Bond, user_id: int) -> bool:
    """含待确认成员：能看到，但还不能操作。"""
    if not bond or not bond.status:
        return False
    m = get_member(db, bond.id, user_id)
    return bool(m and m.state in (_ACTIVE, "pending"))


def is_child_guardian(db: Session, child_id: int, user_id: int) -> bool:
    """该用户是否是这个孩子的定规则者（建档人或共同监督者）。"""
    rows = db.query(Bond).filter(
        Bond.kind == "guardian",
        Bond.subject_type == "child",
        Bond.subject_id == child_id,
        Bond.status == True,  # noqa: E712
    ).all()
    return any(is_bond_guardian(db, bond, user_id) for bond in rows)


# ---------- 关系 ----------

def find_peer_bond(db: Session, a: int, b: int, bond_type: str):
    """已存在的、同时含有这两个人的对等关系（不论谁发起）。"""
    rows = db.query(Bond).join(BondMember, BondMember.bond_id == Bond.id).filter(
        Bond.bond_type == bond_type,
        Bond.kind == "peer",
        Bond.status == True,  # noqa: E712
        BondMember.user_id.in_((a, b)),
    ).all()
    for bond in rows:
        ids = {m.user_id for m in member_rows(db, bond.id, states=("active", "pending"))}
        if ids == {a, b}:
            return bond
    return None


def create_bond(db: Session, owner_id: int, data: BondCreate) -> Bond:
    """建立关系。

    - 对等（伴侣/朋友）：一条记录、两个成员，发起方 active、对方 pending，等对方确认。
    - 家庭：一条记录，发起人是 guardian；被监督方是独立账号时同时写入 ward 成员。
    """
    if data.bond_type in PEER_BOND_TYPES:
        existing = find_peer_bond(db, owner_id, data.subject_id, data.bond_type)
        if existing:
            return existing
        bond = Bond(
            bond_type=data.bond_type, kind="peer", state="pending", status=True,
            owner_id=owner_id, subject_type="user", subject_id=data.subject_id,
            created_by=owner_id,
        )
        db.add(bond)
        db.flush()
        add_member(db, bond.id, owner_id, "peer", _ACTIVE, commit=False)
        add_member(db, bond.id, data.subject_id, "peer", "pending", invited_by=owner_id, commit=False)
        db.commit()
        db.refresh(bond)
        return bond

    bond = Bond(
        bond_type=data.bond_type, kind="guardian", state="active", status=True,
        owner_id=owner_id, subject_type=data.subject_type, subject_id=data.subject_id,
        created_by=owner_id,
    )
    db.add(bond)
    db.flush()
    add_member(db, bond.id, owner_id, "guardian", _ACTIVE, commit=False)
    if data.subject_type == "user":
        add_member(db, bond.id, data.subject_id, "ward", _ACTIVE, commit=False)
    db.commit()
    db.refresh(bond)
    return bond


def accept_bond(db: Session, bond_id: int, user_id: int):
    """对方确认后关系才生效。只有 pending 成员能确认。"""
    bond = get_bond(db, bond_id)
    if not bond or not bond.status or bond.state != "pending":
        return None
    row = get_member(db, bond_id, user_id)
    if not row or row.state != "pending":
        return None
    row.state = _ACTIVE
    row.joined_at = datetime.now()
    bond.state = "active"
    db.add(BondEvent(
        bond_id=bond_id, event_type="bond_accepted", actor_type="subject",
        detail_json=json.dumps({"user_id": user_id}),
    ))
    db.commit()
    db.refresh(bond)
    return bond


def reject_bond(db: Session, bond_id: int, user_id: int):
    bond = get_bond(db, bond_id)
    if not bond or not bond.status or bond.state != "pending":
        return None
    row = get_member(db, bond_id, user_id)
    if not row or row.state != "pending":
        return None
    for m in member_rows(db, bond_id, states=("active", "pending")):
        m.state = "left"
    bond.state = "rejected"
    bond.status = False
    db.add(BondEvent(
        bond_id=bond_id, event_type="bond_rejected", actor_type="subject",
        detail_json=json.dumps({"user_id": user_id}),
    ))
    db.commit()
    db.refresh(bond)
    return bond


def get_bond(db: Session, bond_id: int) -> Bond:
    return db.query(Bond).filter(Bond.id == bond_id).first()


def list_bonds_for_user(db: Session, user_id: int) -> list:
    """用户能看到的所有关系：自己参与的（含待确认的）全部由成员表决定。

    额外保留一条兼容查询：家庭关系里被监督的账号即使是历史脏数据、没有成员行，
    也必须能看到，否则确认约定和申请兑换都没有入口。
    """
    rows = db.query(Bond).join(BondMember, BondMember.bond_id == Bond.id).filter(
        BondMember.user_id == user_id,
        BondMember.state.in_((_ACTIVE, "pending")),
        Bond.status == True,  # noqa: E712
    ).all()
    seen = {b.id for b in rows}
    legacy = db.query(Bond).filter(
        Bond.bond_type == "family",
        Bond.subject_type == "user",
        Bond.subject_id == user_id,
        Bond.status == True,  # noqa: E712
    ).all()
    for bond in legacy:
        if bond.id not in seen:
            rows.append(bond)
    rows.sort(key=lambda b: b.created_at, reverse=True)
    return rows


def peer_info(db: Session, bond: Bond, viewer_id: int) -> tuple:
    """返回 (对方显示名, 对方 id, 视角角色)。

    对等关系两端同权，都返回 owner —— 客户端按「能设约定/能发币」渲染，
    这样伴侣双方看到的能力完全一致，不会再出现一边只能发币、一边只能挨管。
    """
    if bond.kind == "peer":
        others = [m for m in member_rows(db, bond.id, states=("active", "pending"))
                  if m.user_id != viewer_id]
        other_id = others[0].user_id if others else bond.subject_id
        peer = db.query(ParentUser).filter(ParentUser.id == other_id).first()
        return (peer.nickname if peer else "对方"), other_id, "owner"

    m = get_member(db, bond.id, viewer_id)
    if m and m.role == "guardian":
        if bond.subject_type == "user":
            peer = db.query(ParentUser).filter(ParentUser.id == bond.subject_id).first()
            name = peer.nickname if peer else "对方"
        else:
            child = db.query(ChildInfo).filter(ChildInfo.id == bond.subject_id).first()
            name = child.name if child else "孩子"
        return name, bond.subject_id, "owner"

    name = "对方"
    peer = db.query(ParentUser).filter(ParentUser.id == bond.owner_id).first()
    if peer:
        name = peer.nickname
    return name, bond.owner_id, "subject"


def zero_credit(db: Session, bond: Bond, reason: str = "关系结束"):
    """关系结束时把这段关系的币清零。币带不走，这是它区别于积分的地方。"""
    acc = db.query(TimeCreditAccount).filter(TimeCreditAccount.bond_id == bond.id).first()
    if not acc or not (acc.balance or 0):
        return
    before = acc.balance or 0
    acc.balance = 0
    db.add(TimeCreditFlow(
        bond_id=bond.id, subject_type=acc.subject_type, subject_id=acc.subject_id,
        change_amount=-before, balance_before=before, balance_after=0,
        change_type="expire", description=reason,
    ))
    db.commit()


def delete_bond(db: Session, bond_id: int, user_id: int) -> bool:
    """结束关系。

    - 对等：任一端都能结束，结束后双方同时失效；
    - 家庭：主监督者结束整条关系，共同监督者只退出自己。
    """
    bond = get_bond(db, bond_id)
    if not bond or not bond.status:
        return False
    m = get_member(db, bond_id, user_id)
    if not m or m.state not in (_ACTIVE, "pending"):
        return False

    if bond.kind == "peer":
        if m.role != "peer":
            return False
        bond.status = False
        bond.state = "ended"
        for row in member_rows(db, bond_id, states=("active", "pending")):
            row.state = "left"
        db.commit()
        zero_credit(db, bond)
        clear_device_location(db, bond_id)
        return True

    if user_id != bond.owner_id:
        if m.role != "guardian":
            return False
        m.state = "left"
        db.commit()
        return True

    bond.status = False
    bond.state = "ended"
    for row in member_rows(db, bond_id, states=("active", "pending")):
        row.state = "left"
    db.commit()
    zero_credit(db, bond)
    clear_device_location(db, bond_id)
    return True


# ---------- 邀请码 ----------

def _hash_invite(code: str) -> str:
    return hashlib.sha256(code.strip().upper().encode("utf-8")).hexdigest()


def create_invite(db: Session, kind: str, created_by: int, bond: Bond = None,
                  target_user_id: int = None):
    """生成一次性邀请码，返回 (记录, 明文码)。明文只出现在返回值里，不落库。"""
    if kind == "guardian":
        if not bond or not bond.status:
            raise ValueError("关系不存在")
        if len(guardian_ids(db, bond)) >= MAX_GUARDIANS_PER_BOND:
            raise ValueError(f"该关系已有 {MAX_GUARDIANS_PER_BOND} 位监督者")
        # 同一关系下只保留最新一个未使用的码，避免旧码散落在外
        db.query(BondInvite).filter(
            BondInvite.bond_id == bond.id,
            BondInvite.kind == "guardian",
            BondInvite.used_at.is_(None),
        ).delete(synchronize_session=False)
    code = "".join(secrets.choice(_INVITE_ALPHABET) for _ in range(6))
    invite = BondInvite(
        code_hash=_hash_invite(code),
        kind=kind,
        bond_id=bond.id if bond else None,
        target_user_id=target_user_id,
        created_by=created_by,
        expires_at=datetime.now() + timedelta(minutes=INVITE_TTL_MINUTES),
    )
    db.add(invite)
    db.commit()
    db.refresh(invite)
    return invite, code


def redeem_invite(db: Session, code: str, user: ParentUser) -> BondInvite:
    """兑换邀请码。失败抛 ValueError，由接口层转成 400。"""
    invite = db.query(BondInvite).filter(
        BondInvite.code_hash == _hash_invite(code or "")
    ).first()
    if not invite:
        raise ValueError("邀请码无效")
    if invite.used_at is not None:
        raise ValueError("邀请码已被使用")
    if invite.expires_at < datetime.now():
        raise ValueError("邀请码已过期")

    if invite.kind == "guardian":
        if getattr(user, "supervised_only", False):
            raise ValueError("该账号仅用于被监督，不能担任监督者")
        bond = get_bond(db, invite.bond_id)
        if not bond or not bond.status:
            raise ValueError("关系已失效")
        if bond.kind != "guardian":
            raise ValueError("只有家庭关系可以再加一位家人")
        if is_bond_guardian(db, bond, user.id):
            raise ValueError("你已经是该关系的监督者")
        if len(guardian_ids(db, bond)) >= MAX_GUARDIANS_PER_BOND:
            raise ValueError(f"该关系已有 {MAX_GUARDIANS_PER_BOND} 位监督者")
        add_member(db, bond.id, user.id, "guardian", _ACTIVE, invited_by=invite.created_by)
    elif invite.kind == "subject":
        if invite.target_user_id and invite.target_user_id != user.id:
            raise ValueError("这个邀请码不是发给你的")
        existing = db.query(Bond).filter(
            Bond.owner_id == invite.created_by,
            Bond.kind == "guardian",
            Bond.subject_type == "user",
            Bond.subject_id == user.id,
            Bond.status == True,  # noqa: E712
        ).first()
        if existing:
            raise ValueError("你已经是对方家庭关系中的被监督方")
        bond = Bond(
            bond_type="family", kind="guardian", state="active", status=True,
            owner_id=invite.created_by, subject_type="user", subject_id=user.id,
            created_by=invite.created_by,
        )
        db.add(bond)
        db.flush()
        add_member(db, bond.id, invite.created_by, "guardian", _ACTIVE, commit=False)
        add_member(db, bond.id, user.id, "ward", _ACTIVE, commit=False)
        # 被家庭关系绑定的独立账号，从此只能被监督，不能反过来当家长。
        # 注意：user 来自鉴权依赖自己的会话，这里必须在本会话里重新取一次才改得动。
        subject = db.query(ParentUser).filter(ParentUser.id == user.id).first()
        if subject is not None:
            subject.supervised_only = True
            user.supervised_only = True
        # 之前的家长会话一律失效：重新登录才会拿到孩子身份，避免旧令牌继续当家长
        from app.crud.session import revoke_all_sessions
        revoke_all_sessions(db, user.id, reason="supervised")
    else:
        raise ValueError("邀请码类型未知")

    invite.used_by = user.id
    invite.used_at = datetime.now()
    db.commit()
    db.refresh(invite)
    return invite


# ---------- 约定 ----------

def create_commitment(db: Session, creator_id: int, data: CommitmentCreate) -> Commitment:
    # 监督型约定初始为 pending，必须被对方确认后才 active。
    # 「我的约定」（solo）只关乎自己，一个人说了就算，直接生效——
    # 让自己给自己点一次「同意」是没意义的形式主义。
    now = datetime.now()
    days = data.period_days or DEFAULT_PERIOD_DAYS
    start = data.start_at or now
    mode = (getattr(data, "mode", None) or "supervise").lower()
    active_now = mode == "solo"
    c = Commitment(
        bond_id=data.bond_id, creator_id=creator_id, title=data.title,
        rules_json=data.rules_json or "{}",
        status="active" if active_now else "pending",
        accepted=active_now,
        accepted_at=now if active_now else None,
        start_at=data.start_at, end_at=data.end_at,
        period_days=days, period_start=start,
        period_end=start + timedelta(days=days), round_no=1,
        share_location=bool(getattr(data, "share_location", False)),
        ai_auto_reward=bool(getattr(data, "ai_auto_reward", False)),
        mode=mode,
    )
    db.add(c)
    db.commit()
    db.refresh(c)
    return c


def _done_days(db: Session, c: Commitment, start: datetime, end: datetime) -> dict:
    """本期每个参与方各有几天做到。

    只看事实事件（fulfill），不看承诺。actor 形如 user:12 / child:5，
    这样「谁做到」是可区分的——共同奖励要双方都达标才发，就必须分得清。
    """
    # MySQL 的 DATETIME(0) 会把 .5 秒以上的时间进位，导致「刚确认就上报」的那条事件
    # 落在 period_start 之前 1 秒。留一秒容差，比精确比较更符合业务含义。
    lo = start - timedelta(seconds=1)
    hi = end + timedelta(seconds=1)
    rows = db.query(BondEvent).filter(
        BondEvent.bond_id == c.bond_id,
        BondEvent.commitment_id == c.id,
        BondEvent.event_type == "fulfill",
        BondEvent.created_at >= lo,
        BondEvent.created_at <= hi,
    ).all()
    days = {}
    for row in rows:
        key = row.actor_type or "subject"
        days.setdefault(key, set()).add(row.created_at.date())
    return {k: len(v) for k, v in days.items()}


def _expected_actors(db: Session, bond: Bond) -> list:
    """本期应该有谁在履约。家庭关系按 child 档案记，对等关系按人记。"""
    if bond.kind == "peer":
        return [f"user:{m.user_id}" for m in member_rows(db, bond.id)]
    if bond.subject_type == "child":
        return [f"guardian:{m.user_id}" for m in member_rows(db, bond.id, ("active",))
                if m.role == "guardian"] + [f"child:{bond.subject_id}"]
    return [f"user:{bond.subject_id}"]


def settle_commitment(db: Session, c: Commitment, force: bool = False) -> Commitment:
    """结算一期。到期自动结算；也可由任一方手动提前结算。

    个人部分按各自做到的天数发（守约的人不会被拖累），
    共同奖励只在**双方都达成**时才发，而且由系统发，不由某一方发——
    否则「一起」就退化成「我给你发币」的施舍关系。
    """
    if not c or c.status != "active":
        return None
    now = datetime.now()
    if not force and c.period_end and c.period_end > now:
        return None
    bond = get_bond(db, c.bond_id)
    if not bond:
        return None

    start = c.period_start or c.created_at or now
    end = min(c.period_end or now, now) if force else (c.period_end or now)
    total_days = max((end.date() - start.date()).days + 1, 1)
    done = _done_days(db, c, start, end)
    expected = _expected_actors(db, bond)

    if bond.kind == "peer":
        owner_days = sum(d for k, d in done.items() if k.startswith("user:"))
        ward_days = 0
        both_ok = all(done.get(a, 0) >= total_days for a in expected)
    else:
        owner_days = sum(d for k, d in done.items() if k.startswith("guardian:"))
        ward_days = sum(d for k, d in done.items() if k.startswith("child:") or k.startswith("user:"))
        ward_keys = [a for a in expected if not a.startswith("guardian:")]
        both_ok = bool(ward_keys) and all(done.get(a, 0) >= total_days for a in ward_keys)

    # 个人部分：做到几天算几天，每 10 分钟一天
    credit_minutes = (owner_days + ward_days) * MINUTES_PER_DONE_DAY
    # 共同奖励只对等关系才有意义：家庭里只有执行方在履约，见证方不承担约定，
    # 给他也发一笔「共同奖励」等于凭空印币。
    bonus = PERIOD_BONUS_MINUTES if (both_ok and bond.kind == "peer") else 0

    c.status = "settled"
    c.settled_at = now
    # 这一期结束后坐标不再有效：清掉，避免「期都过去了还能看到昨天在哪」。
    if not location_sharing_on(db, c.bond_id):
        clear_device_location(db, c.bond_id)
    db.add(BondEvent(
        bond_id=c.bond_id, commitment_id=c.id, event_type="settle", actor_type="system",
        detail_json=json.dumps({
            "round_no": c.round_no, "total_days": total_days,
            "owner_days": owner_days, "ward_days": ward_days,
            "passed": both_ok, "credit": credit_minutes + bonus,
        }),
    ))
    db.commit()

    journal = _build_journal(db, bond, c, start, end, total_days,
                             owner_days, ward_days, both_ok, credit_minutes + bonus)
    if credit_minutes + bonus > 0:
        adjust_credit(db, bond, credit_minutes + bonus, change_type="settle",
                      description=f"第 {c.round_no} 期结算",
                      ref_type="commitment", ref_id=c.id)
    if journal:
        journal.credit_minutes = credit_minutes + bonus
        db.commit()
    db.refresh(c)
    return c


def _build_journal(db: Session, bond: Bond, c: Commitment, start: datetime, end: datetime,
                   total_days: int, owner_days: int, ward_days: int,
                   passed: bool, credit: int):
    """自动排版一页：照片、一句话串、关键事件，全部取自已有数据。"""
    photos, notes = [], []
    lo, hi = start - timedelta(seconds=1), end + timedelta(seconds=1)
    child_id = bond.subject_id if bond.subject_type == "child" else None
    if child_id:
        rows = db.query(DailyCheckRecord).filter(
            DailyCheckRecord.child_id == child_id,
            DailyCheckRecord.check_time >= lo,
            DailyCheckRecord.check_time <= hi,
        ).order_by(DailyCheckRecord.check_time.desc()).limit(30).all()
        for row in rows:
            for url in (row.image_urls or "").split(","):
                url = url.strip()
                if url and url not in photos and len(photos) < 6:
                    photos.append(url)
            if row.content and len(notes) < 3:
                notes.append(row.content.strip()[:60])

    quotes = []
    for e in db.query(BondEvent).filter(
        BondEvent.bond_id == bond.id,
        BondEvent.created_at >= lo,
        BondEvent.created_at <= hi,
        BondEvent.event_type.in_(("grant", "commitment_accepted", "bond_accepted", "settle")),
    ).order_by(BondEvent.created_at.asc()).limit(5).all():
        quotes.append({"type": e.event_type, "at": e.created_at.isoformat()})

    summary = json.dumps({
        "photos": photos, "notes": notes, "quotes": quotes,
    }, ensure_ascii=False)
    journal = BondJournal(
        bond_id=bond.id, commitment_id=c.id, round_no=c.round_no, title=c.title,
        period_start=start, period_end=end, total_days=total_days,
        owner_days=owner_days, ward_days=ward_days, passed=passed,
        credit_minutes=credit, summary_json=summary,
    )
    db.add(journal)
    db.commit()
    db.refresh(journal)
    return journal


def renew_commitment(db: Session, c: Commitment, user_id: int, period_days: int = None) -> Commitment:
    """续一期：内容照抄，重新确认，从今天起算。

    续期不是「延长」，而是开新一期——断签不算失败，重新开始没有心理负担。
    """
    bond = get_bond(db, c.bond_id)
    if not bond or not bond.status or (bond.state or "active") != "active":
        return None
    if not is_bond_guardian(db, bond, user_id):
        return None
    days = period_days or c.period_days or DEFAULT_PERIOD_DAYS
    now = datetime.now()
    nxt = Commitment(
        bond_id=c.bond_id, creator_id=user_id, title=c.title, rules_json=c.rules_json,
        status="pending", period_days=days, period_start=now,
        period_end=now + timedelta(days=days), round_no=(c.round_no or 1) + 1,
        # 位置共享跟着约定走：续期也要对方重新确认一次，不是永久授权
        share_location=bool(getattr(c, "share_location", False)),
    )
    db.add(nxt)
    db.commit()
    db.refresh(nxt)
    return nxt


def list_journal(db: Session, bond_id: int) -> list:
    return db.query(BondJournal).filter(
        BondJournal.bond_id == bond_id
    ).order_by(BondJournal.period_start.desc()).all()


def get_journal(db: Session, journal_id: int):
    return db.query(BondJournal).filter(BondJournal.id == journal_id).first()


def set_journal_note(db: Session, journal_id: int, user_id: int, note: str):
    """补一句话。关系结束后只读，能看不能加。"""
    journal = get_journal(db, journal_id)
    if not journal:
        return None
    bond = get_bond(db, journal.bond_id)
    if not bond or not is_bond_member(db, bond, user_id):
        return None
    if not bond.status or (bond.state or "") == "ended":
        return None
    journal.note = (note or "").strip()[:200] or None
    db.commit()
    db.refresh(journal)
    return journal


def accept_commitment(db: Session, commitment_id: int, user_id: int,
                      child_id: int = None) -> Commitment:
    """确认约定。

    家庭关系里执行端可能是孩子档案（没有账号），这时由这台手机上的小孩会话带入 child_id；
    对等关系里任何一端都能确认，但发起人不能确认自己定的规则。
    """
    c = db.query(Commitment).filter(Commitment.id == commitment_id).first()
    if not c:
        return None
    bond = get_bond(db, c.bond_id)
    if not bond or not bond.status or (bond.state or "active") != "active":
        return None

    m = get_member(db, bond.id, user_id)
    if bond.kind == "peer":
        if not m or m.state != _ACTIVE or m.role != "peer":
            return None
        if c.creator_id == user_id:
            return None
    else:
        is_ward = (
            (bond.subject_type == "user" and bond.subject_id == user_id)
            or (bond.subject_type == "child" and child_id is not None
                and bond.subject_id == child_id)
        )
        if not is_ward:
            return None

    if c.accepted:
        return c
    now = datetime.now()
    c.accepted = True
    c.accepted_at = now
    c.status = "active"
    # 期从「对方确认」那一刻开始算，不是从发起那一刻——否则对方三天后才确认，
    # 他到手就已经只剩四天了。
    days = c.period_days or DEFAULT_PERIOD_DAYS
    c.period_days = days
    c.period_start = now
    c.period_end = now + timedelta(days=days)
    db.add(BondEvent(
        bond_id=c.bond_id, commitment_id=c.id,
        event_type="grant", actor_type="subject",
        detail_json=json.dumps({"commitment_id": c.id, "action": "accepted"}),
    ))
    db.commit()
    db.refresh(c)
    return c


def end_commitment(db: Session, commitment_id: int, user_id: int) -> Commitment:
    c = db.query(Commitment).filter(Commitment.id == commitment_id).first()
    if not c or not is_bond_owner(db, get_bond(db, c.bond_id), user_id):
        return None
    c.status = "ended"
    c.end_at = datetime.now()
    db.commit()
    db.refresh(c)
    return c


def list_commitments(db: Session, bond_id: int) -> list:
    return db.query(Commitment).filter(
        Commitment.bond_id == bond_id
    ).order_by(Commitment.created_at.desc()).all()


def get_commitment(db: Session, commitment_id: int) -> Commitment:
    return db.query(Commitment).filter(Commitment.id == commitment_id).first()


# ---------- 共同约定：每天各自打卡 ----------

def _day_start(dt: datetime = None) -> datetime:
    dt = dt or datetime.now()
    return datetime(dt.year, dt.month, dt.day)


def actor_of(bond: Bond, user_id: int, child_id: int = None) -> str:
    """一个人在一条关系里的身份写法，和 BondEvent.actor_type 保持一致。

    对等关系按人记（user:12）；家庭关系里孩子没有账号，按 child:5 记，
    大人代为操作时记成 guardian:12 —— 这样「谁做到」永远分得清。
    """
    if bond.kind == "peer":
        return f"user:{user_id}"
    if child_id:
        return f"child:{child_id}"
    if bond.subject_type == "child" and user_id == bond.subject_id:
        return f"child:{user_id}"
    return f"guardian:{user_id}"


def peer_actor_of(db: Session, bond: Bond, actor: str) -> list:
    """这条约定上「对方」可能是哪些 actor。共同约定要知道另一半有没有点亮。"""
    if bond.kind == "peer":
        return [f"user:{m.user_id}" for m in member_rows(db, bond.id)
                if f"user:{m.user_id}" != actor]
    if bond.subject_type == "child":
        if actor.startswith("child:"):
            return [f"guardian:{m.user_id}" for m in member_rows(db, bond.id)
                    if m.role == "guardian"]
        return [f"child:{bond.subject_id}"]
    return [f"user:{bond.subject_id}"] if f"user:{bond.subject_id}" != actor else []


def today_checks(db: Session, commitment_id: int) -> list:
    return db.query(CommitmentCheck).filter(
        CommitmentCheck.commitment_id == commitment_id,
        CommitmentCheck.check_date == _day_start(),
    ).all()


def check_commitment(db: Session, c: Commitment, actor: str,
                     actor_name: str = None) -> CommitmentCheck:
    """今天的打卡：同一个人同一天只记一次，重复点不叠加。

    打卡成功顺手做两件事：给打的人加一颗星、落一条 fulfill 事件。
    事件是为了让结算/记录册继续沿用「按天算做到」的老口径，不用另开一套统计。
    """
    day = _day_start()
    exists = db.query(CommitmentCheck).filter(
        CommitmentCheck.commitment_id == c.id,
        CommitmentCheck.actor == actor,
        CommitmentCheck.check_date == day,
    ).first()
    if exists:
        return exists
    row = CommitmentCheck(
        bond_id=c.bond_id, commitment_id=c.id, actor=actor,
        actor_name=actor_name, check_date=day,
    )
    db.add(row)
    db.add(BondEvent(
        bond_id=c.bond_id, commitment_id=c.id, event_type="fulfill",
        actor_type=actor, detail_json=json.dumps({"mode": c.mode or "joint"}),
    ))
    db.commit()
    db.refresh(row)
    _award_actor_star(db, actor, 1)
    return row


def uncheck_commitment(db: Session, c: Commitment, actor: str) -> bool:
    """点错了就撤回来：连当天那条 fulfill 事件一起撤，结算才不会多算一天。"""
    day = _day_start()
    row = db.query(CommitmentCheck).filter(
        CommitmentCheck.commitment_id == c.id,
        CommitmentCheck.actor == actor,
        CommitmentCheck.check_date == day,
    ).first()
    if not row:
        return False
    db.delete(row)
    db.query(BondEvent).filter(
        BondEvent.commitment_id == c.id,
        BondEvent.event_type == "fulfill",
        BondEvent.actor_type == actor,
        BondEvent.created_at >= day,
    ).delete(synchronize_session=False)
    db.commit()
    _award_actor_star(db, actor, -1)
    return True


def _award_actor_star(db: Session, actor: str, delta: int):
    """打卡长星星：大人记在自己账上，孩子记在儿童档案上。"""
    try:
        kind, _, raw = actor.partition(":")
        target_id = int(raw)
    except (ValueError, AttributeError):
        return
    if kind in ("user", "guardian"):
        u = db.query(ParentUser).filter(ParentUser.id == target_id).first()
        if not u:
            return
        u.available_score = max(0.0, float(u.available_score or 0) + delta)
        if delta > 0:
            u.total_score = float(u.total_score or 0) + delta
    elif kind == "child":
        ch = db.query(ChildInfo).filter(ChildInfo.id == target_id).first()
        if not ch:
            return
        ch.available_score = max(0.0, float(ch.available_score or 0) + delta)
        if delta > 0:
            ch.total_score = float(ch.total_score or 0) + delta
    else:
        return
    db.commit()


def star_pair(db: Session, bond: Bond, user_id: int) -> dict:
    """两个人各自的星星。TA 是大人就看账号，是孩子就看档案。"""
    me = db.query(ParentUser).filter(ParentUser.id == user_id).first()
    name, peer_id, _role = peer_info(db, bond, user_id)
    if bond.kind == "peer":
        peer = db.query(ParentUser).filter(ParentUser.id == peer_id).first()
        peer_stars = float(peer.available_score or 0) if peer else 0.0
        peer_type = "user"
    elif bond.subject_type == "child":
        ch = db.query(ChildInfo).filter(ChildInfo.id == bond.subject_id).first()
        peer_stars = float(ch.available_score or 0) if ch else 0.0
        peer_type = "child"
    else:
        peer = db.query(ParentUser).filter(ParentUser.id == peer_id).first()
        peer_stars = float(peer.available_score or 0) if peer else 0.0
        peer_type = "user"
    return {
        "my_name": (me.nickname if me and me.nickname else "我"),
        "my_stars": float(me.available_score or 0) if me else 0.0,
        "peer_name": name,
        "peer_stars": peer_stars,
        "peer_type": peer_type,
        "peer_id": peer_id,
    }


def request_end_commitment(db: Session, c: Commitment, user_id: int,
                           two_person: bool) -> Commitment:
    """解除一条约定。

    共同约定必须双方同意：第一次点只是「提出解除」，等对方点头才真的结束；
    单人约定和别人已经不在的约定，一个人就能结束。
    """
    if c is None:
        return None
    bond = get_bond(db, c.bond_id)
    if not bond or not is_bond_member(db, bond, user_id):
        return None
    if not two_person:
        c.end_requested_by = None
        c.end_requested_at = None
        c.status = "ended"
        c.end_at = datetime.now()
        db.commit()
        db.refresh(c)
        return c
    if c.end_requested_by and c.end_requested_by != user_id:
        # 对方已经提过解除，我这一下就是「同意」
        c.status = "ended"
        c.end_at = datetime.now()
        c.end_requested_by = None
        c.end_requested_at = None
        db.commit()
        db.refresh(c)
        return c
    c.end_requested_by = user_id
    c.end_requested_at = datetime.now()
    db.commit()
    db.refresh(c)
    return c


def cancel_end_request(db: Session, c: Commitment, user_id: int) -> Commitment:
    if c is None or c.end_requested_by != user_id:
        return None
    c.end_requested_by = None
    c.end_requested_at = None
    db.commit()
    db.refresh(c)
    return c


# ---------- 时间币 ----------

def _get_or_create_account(db: Session, bond: Bond) -> TimeCreditAccount:
    acc = db.query(TimeCreditAccount).filter(TimeCreditAccount.bond_id == bond.id).first()
    if not acc:
        acc = TimeCreditAccount(
            bond_id=bond.id, subject_type=bond.subject_type, subject_id=bond.subject_id,
        )
        db.add(acc)
        db.commit()
        db.refresh(acc)
    return acc


def get_account(db: Session, bond: Bond) -> TimeCreditAccount:
    return _get_or_create_account(db, bond)


def adjust_credit(
    db: Session, bond: Bond, minutes: int,
    change_type: str, description: str = None, ref_type: str = None, ref_id: int = None,
) -> TimeCreditFlow:
    """原子记账：先读余额再写流水，流水与余额同事务提交。"""
    acc = _get_or_create_account(db, bond)
    before = acc.balance or 0
    after = before + minutes
    acc.balance = after
    if minutes > 0:
        acc.total_earned = (acc.total_earned or 0) + minutes
    flow = TimeCreditFlow(
        bond_id=bond.id, subject_type=acc.subject_type, subject_id=acc.subject_id,
        change_amount=minutes, balance_before=before, balance_after=after,
        change_type=change_type, ref_type=ref_type, ref_id=ref_id,
        description=description,
    )
    db.add(flow)
    db.commit()
    db.refresh(flow)
    return flow


def list_flows(db: Session, bond: Bond, limit: int = 50) -> list:
    return db.query(TimeCreditFlow).filter(
        TimeCreditFlow.bond_id == bond.id
    ).order_by(TimeCreditFlow.created_at.desc()).limit(limit).all()


# ---------- 见证事件 ----------

def add_event(db: Session, bond_id: int, event_type: str, actor_type: str = "subject",
              detail_json: str = "{}", commitment_id: int = None) -> BondEvent:
    e = BondEvent(
        bond_id=bond_id, event_type=event_type, actor_type=actor_type,
        detail_json=detail_json or "{}", commitment_id=commitment_id,
    )
    db.add(e)
    db.commit()
    db.refresh(e)
    return e


def list_events(db: Session, bond_id: int, limit: int = 100) -> list:
    return db.query(BondEvent).filter(
        BondEvent.bond_id == bond_id
    ).order_by(BondEvent.created_at.desc()).limit(limit).all()


def has_recent_abnormal_event(db: Session, bond_id: int, since: datetime) -> bool:
    """承诺期间是否发生过异常：授权撤销/服务关闭/卸载/登出/违约。"""
    abnormal = ("revoke", "service_off", "uninstall", "logout", "breach")
    return db.query(BondEvent).filter(
        BondEvent.bond_id == bond_id,
        BondEvent.event_type.in_(abnormal),
        BondEvent.created_at >= since,
    ).first() is not None


# ---------- 兑换 ----------

def create_redemption(db: Session, bond: Bond, requester_id: int,
                      data: RedemptionCreate) -> Redemption:
    r = Redemption(
        bond_id=bond.id, subject_type=bond.subject_type, subject_id=bond.subject_id,
        requester_id=requester_id,
        credit_amount=data.credit_amount, reward_type=data.reward_type,
        reward_json=data.reward_json or "{}", status="pending",
    )
    db.add(r)
    db.commit()
    db.refresh(r)
    return r


def review_redemption(db: Session, redemption_id: int, approver_id: int,
                      approve: bool, remark: str = None) -> Redemption:
    """审批。

    兜底一条：谁提的谁不能批。对等关系两端同权，如果不拦，兑换就等于自己批自己，
    时间币的约束力会立刻归零。
    """
    r = db.query(Redemption).filter(Redemption.id == redemption_id).first()
    if not r or r.status != "pending":
        return None
    bond = get_bond(db, r.bond_id)
    if not is_bond_owner(db, bond, approver_id):
        return None
    if r.requester_id and r.requester_id == approver_id:
        return None

    r.status = "approved" if approve else "rejected"
    r.approver_id = approver_id
    r.remark = remark
    r.reviewed_at = datetime.now()
    if approve:
        # 批准即支出：币从这段关系的账户扣除
        adjust_credit(
            db, bond, -r.credit_amount,
            change_type="redeem", description=f"兑换批准 #{r.id}",
            ref_type="redemption", ref_id=r.id,
        )
    db.commit()
    db.refresh(r)
    return r


def list_redemptions(db: Session, bond_id: int, status: str = None) -> list:
    q = db.query(Redemption).filter(Redemption.bond_id == bond_id)
    if status:
        q = q.filter(Redemption.status == status)
    return q.order_by(Redemption.created_at.desc()).all()


# ---------- 设备授权码 ----------

def _hash_device_code(code: str) -> str:
    return hashlib.sha256(code.strip().upper().encode("utf-8")).hexdigest()


def create_device_code(db: Session, bond: Bond, user_id: int):
    """家长在自己手机上生成一次性设备码。

    孩子不需要有账号，家长也不需要交出密码——这是这条路径存在的全部理由。
    """
    if not bond or not bond.status:
        raise ValueError("关系不存在")
    if bond.kind != "guardian" or bond.subject_type != "child":
        raise ValueError("只有「TA 用这台手机」的家庭关系可以生成设备码")
    if not is_bond_guardian(db, bond, user_id):
        raise ValueError("只有定规则的一方可以生成")
    # 同一个孩子只保留最新一个未使用的码，旧码作废
    db.query(DeviceCode).filter(
        DeviceCode.child_id == bond.subject_id,
        DeviceCode.used_at.is_(None),
    ).delete(synchronize_session=False)
    code = "".join(secrets.choice(_INVITE_ALPHABET) for _ in range(6))
    row = DeviceCode(
        code_hash=_hash_device_code(code), bond_id=bond.id, child_id=bond.subject_id,
        created_by=user_id, expires_at=datetime.now() + timedelta(minutes=DEVICE_CODE_TTL_MINUTES),
    )
    db.add(row)
    db.commit()
    return row, code


def redeem_device_code(db: Session, code: str, device_id: str = None):
    """孩子手机输入码 → 拿到 (关系, 孩子档案)。不产生新账号。"""
    row = db.query(DeviceCode).filter(
        DeviceCode.code_hash == _hash_device_code(code or "")
    ).first()
    if not row:
        raise ValueError("这串码不对，再检查一下")
    if row.used_at is not None:
        raise ValueError("这串码已经用过了，让家长重新生成一个")
    if row.expires_at < datetime.now():
        raise ValueError("码过期了，让家长重新生成一个")
    bond = get_bond(db, row.bond_id)
    if not bond or not bond.status:
        raise ValueError("这段关系已经结束了")
    row.used_at = datetime.now()
    row.used_device = (device_id or "")[:80]
    # 一台手机对应一个孩子：重新授权就覆盖旧记录，不堆历史。
    # 新记录按 (关系, 孩子) 定位，这样同一孩子换一段关系也不会串台。
    device = db.query(BondDevice).filter(
        BondDevice.bond_id == bond.id, BondDevice.child_id == row.child_id,
    ).first()
    if device:
        device.last_seen_at = datetime.now()
    else:
        db.add(BondDevice(child_id=row.child_id, bond_id=bond.id,
                          last_seen_at=datetime.now()))
    db.commit()
    return bond, row.child_id


def location_sharing_on(db: Session, bond_id: int) -> bool:
    """这一期有没有开启位置共享。

    只有「双方确认过 + 仍在这一期内 + 约定里明确勾了」才算开。
    约定结束、期已过、没人确认，坐标都不该被写入或继续展示。
    """
    now = datetime.now()
    rows = db.query(Commitment).filter(
        Commitment.bond_id == bond_id,
        Commitment.status == "active",
        Commitment.accepted == True,
        Commitment.share_location == True,
    ).all()
    for c in rows:
        if c.period_end and c.period_end < now:
            continue
        return True
    return False


def clear_device_location(db: Session, bond_id: int):
    """停共享 / 结束关系：坐标立刻抹掉，但「最后连上时间」保留给失联告知。"""
    for row in db.query(BondDevice).filter(BondDevice.bond_id == bond_id).all():
        row.last_lat = None
        row.last_lng = None
        row.last_location_text = None
        row.location_at = None
    db.commit()


def touch_bond_device(db: Session, bond_id: int, member_user_id: int = None,
                      child_id: int = None, lat=None, lng=None, text_addr=None,
                      share_location: bool = False) -> dict:
    """设备报个到：心跳更新「最后连上」，坐标只有约定开了才写。

    约定没开还硬报坐标时，服务端只记心跳、丢掉坐标——不能让客户端
    靠「我不报」来偷偷降低透明度，也不能绕过约定把位置塞进来。
    """
    device = None
    if member_user_id is not None:
        device = db.query(BondDevice).filter(
            BondDevice.bond_id == bond_id,
            BondDevice.member_user_id == member_user_id,
        ).first()
    if not device and child_id is not None:
        device = db.query(BondDevice).filter(
            BondDevice.bond_id == bond_id, BondDevice.child_id == child_id,
        ).first()
    if not device:
        device = BondDevice(
            bond_id=bond_id, member_user_id=member_user_id, child_id=child_id,
            last_seen_at=datetime.now(),
        )
        db.add(device)
    device.last_seen_at = datetime.now()
    if lat is not None and lng is not None and share_location:
        device.last_lat = lat
        device.last_lng = lng
        device.last_location_text = (text_addr or "")[:120] or None
        device.location_at = datetime.now()
    db.commit()
    return {"ok": True, "location_shared": bool(share_location)}


# 兼容旧调用名
touch_child_device = touch_bond_device


def device_status(db: Session, bond: Bond, viewer_user_id: int = None,
                  viewer_child_id: int = None) -> dict:
    """查看**被监督方**的设备状态：多久没连上 + 最后位置。

    对等关系两端互为监督者，所以 A 看到 B 的、B 看到 A 的；
    不对等关系只有家长看孩子（被监督者不看家长的位置）。
    分不出卸载、关机、没网、手机丢了，所以只给事实、不给结论。
    """
    if not bond or not bond.status:
        return {"has_device": False}

    device = None
    if bond.kind == "peer":
        if viewer_user_id is None:
            return {"has_device": False}
        peers = [m.user_id for m in member_rows(db, bond.id)
                 if m.role == "peer" and m.user_id != viewer_user_id]
        if not peers:
            return {"has_device": False}
        device = db.query(BondDevice).filter(
            BondDevice.bond_id == bond.id,
            BondDevice.member_user_id == peers[0],
        ).first()
    else:
        # 不对等：只有监督者能看被监督方
        if viewer_user_id is None or not is_bond_guardian(db, bond, viewer_user_id):
            return {"has_device": False}
        if bond.subject_type == "child":
            device = db.query(BondDevice).filter(
                BondDevice.bond_id == bond.id, BondDevice.child_id == bond.subject_id,
            ).first()
        else:
            device = db.query(BondDevice).filter(
                BondDevice.bond_id == bond.id, BondDevice.member_user_id == bond.subject_id,
            ).first()
    if not device:
        return {"has_device": False}

    sharing = location_sharing_on(db, bond.id)
    now = datetime.now()
    last = device.last_seen_at
    hours = int((now - last).total_seconds() // 3600) if last else None
    return {
        "has_device": True,
        "device_label": device.device_label,
        "last_seen_at": last.isoformat() if last else None,
        "hours_offline": hours,
        "days_offline": (hours // 24) if hours is not None else None,
        "share_location": sharing,
        "last_location": {
            "lat": float(device.last_lat) if device.last_lat is not None else None,
            "lng": float(device.last_lng) if device.last_lng is not None else None,
            "text": device.last_location_text,
            "at": device.location_at.isoformat() if device.location_at else None,
        } if sharing and device.last_lat is not None else None,
    }
