from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime


class BondCreate(BaseModel):
    bond_type: str = Field(default="couple", pattern="^(couple|family|friend)$")
    subject_type: str = Field(default="user", pattern="^(user|child)$")
    subject_id: int = Field(gt=0)


class BondResponse(BaseModel):
    id: int
    bond_type: str
    kind: str = "peer"
    state: str = "active"
    owner_id: int
    subject_type: str
    subject_id: int
    status: bool
    created_at: datetime

    class Config:
        from_attributes = True


class BondView(BaseModel):
    """给客户端的视图：带上对方昵称与我在其中的位置。

    state=pending 且 awaiting_me=true 时，客户端必须显示「同意 / 拒绝」，
    因为这段关系在对等关系里要对方点头才算数。
    """
    bond: BondResponse
    peer_name: str
    peer_id: int
    role: str  # owner / subject
    state: str = "active"
    awaiting_me: bool = False
    # 「一起」页要把人认出来：有手机号就显示后四位，没有（孩子档案）就给孩子标记
    peer_phone: Optional[str] = None
    peer_type: str = "user"


class CommitmentCreate(BaseModel):
    bond_id: Optional[int] = Field(default=None, gt=0)
    title: str = Field(..., min_length=1, max_length=100)
    rules_json: str = "{}"
    start_at: Optional[datetime] = None
    end_at: Optional[datetime] = None
    period_days: Optional[int] = Field(default=None, ge=1, le=90)
    # 位置共享是约定项：默认关，必须明确写 true 才开
    share_location: bool = False
    # 监督者可按约定授权 AI 自动发虚拟星；时间币不在此列
    ai_auto_reward: bool = False
    # supervise 监督型（旧）/ joint 共同（两人各一半）/ solo 我的（一个人）
    mode: str = Field(default="supervise", pattern="^(supervise|joint|solo)$")


class CommitmentResponse(BaseModel):
    id: int
    bond_id: int
    creator_id: int
    title: str
    rules_json: str
    status: str
    accepted: bool
    accepted_at: Optional[datetime]
    start_at: Optional[datetime]
    end_at: Optional[datetime]
    period_days: Optional[int] = 7
    share_location: bool = False
    ai_auto_reward: bool = False
    period_start: Optional[datetime] = None
    period_end: Optional[datetime] = None
    round_no: Optional[int] = 1
    settled_at: Optional[datetime] = None
    created_at: datetime
    mode: str = "supervise"
    end_requested_by: Optional[int] = None
    # 今天的打卡情况：我做到没、对方做到没、今天一共几个人做到
    my_checked: bool = False
    peer_checked: bool = False
    today_checks: int = 0
    peer_actor: Optional[str] = None
    my_actor: Optional[str] = None

    class Config:
        from_attributes = True


class StarPair(BaseModel):
    """一段关系里两个人各自的星星。TA 可能是大人，也可能是孩子档案。"""

    my_name: str = "我"
    my_stars: float = 0
    peer_name: str = "对方"
    peer_stars: float = 0
    peer_type: str = "user"
    peer_id: int = 0


class CommitmentRenew(BaseModel):
    period_days: Optional[int] = Field(default=None, ge=1, le=90)


class JournalResponse(BaseModel):
    """记录册的一页。读者端只渲染，不再二次加工。"""
    id: int
    bond_id: int
    commitment_id: Optional[int]
    round_no: int
    title: Optional[str]
    period_start: Optional[datetime]
    period_end: Optional[datetime]
    total_days: int
    owner_days: int
    ward_days: int
    passed: bool
    credit_minutes: int
    summary_json: str = "{}"
    note: Optional[str]
    created_at: datetime

    class Config:
        from_attributes = True


class JournalNote(BaseModel):
    note: str = Field(default="", max_length=200)


class DeviceActivate(BaseModel):
    code: str = Field(..., min_length=6, max_length=6)
    device_id: Optional[str] = Field(default=None, max_length=80)


class DeviceHeartbeat(BaseModel):
    """孩子设备心跳：位置可选，服务端只留最新一条。"""
    lat: Optional[float] = None
    lng: Optional[float] = None
    text: Optional[str] = Field(default=None, max_length=120)


class CreditAccountResponse(BaseModel):
    subject_type: str
    subject_id: int
    balance: int
    total_earned: int

    class Config:
        from_attributes = True


class CreditGrant(BaseModel):
    """发放时间币。

    账户挂在关系上，不再按人记账，所以 subject_type/subject_id 只是老客户端的兼容字段，
    传了也不看，统一记到这条关系的账户里。
    """
    subject_type: str = Field(default="user", pattern="^(user|child)$")
    subject_id: Optional[int] = None
    minutes: int = Field(gt=0, le=10080)
    description: Optional[str] = None


class CreditFlowResponse(BaseModel):
    id: int
    subject_type: str
    subject_id: int
    change_amount: int
    balance_before: int
    balance_after: int
    change_type: str
    description: Optional[str]
    created_at: datetime

    class Config:
        from_attributes = True


class BondEventCreate(BaseModel):
    """客户端上报本机状态证据。"""
    bond_id: Optional[int] = Field(default=None, gt=0)
    commitment_id: Optional[int] = None
    event_type: str = Field(..., pattern="^(grant|revoke|service_off|uninstall|login|logout|breach|fulfill|expire)$")
    detail_json: str = "{}"


class BondEventResponse(BaseModel):
    id: int
    bond_id: int
    commitment_id: Optional[int]
    event_type: str
    actor_type: str
    detail_json: str
    created_at: datetime

    class Config:
        from_attributes = True


class RedemptionCreate(BaseModel):
    """申请兑换。subject_* 同样是兼容字段，账户按关系走。"""
    bond_id: Optional[int] = Field(default=None, gt=0)
    subject_type: str = Field(default="user", pattern="^(user|child)$")
    subject_id: Optional[int] = None
    credit_amount: int = Field(gt=0, le=10080)
    reward_type: str = Field(default="virtual", pattern="^(virtual|real)$")
    reward_json: str = "{}"


class RedemptionReview(BaseModel):
    approve: bool
    remark: Optional[str] = None


class RedemptionResponse(BaseModel):
    id: int
    bond_id: int
    subject_type: str
    subject_id: int
    credit_amount: int
    reward_type: str
    reward_json: str
    status: str
    remark: Optional[str]
    created_at: datetime
    reviewed_at: Optional[datetime]

    class Config:
        from_attributes = True


class InviteChildRequest(BaseModel):
    """邀请孩子用自己的账号加入家庭关系。"""
    phone: str = Field(..., min_length=11, max_length=11)


class InviteJoinRequest(BaseModel):
    """兑换一次性邀请码。"""
    code: str = Field(..., min_length=6, max_length=6)
