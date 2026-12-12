from sqlalchemy import (
    Column, Integer, String, DateTime, Boolean, ForeignKey, Text, UniqueConstraint, DECIMAL,
)
from sqlalchemy.sql import func
from app.db.session import Base


class Bond(Base):
    """一段关系：一条记录代表一段关系，参与者全部在 BondMember 里。

    kind 决定权利结构，只有两种：
      peer     —— 对等（伴侣、朋友）。两端同权，共用一本账。
      guardian —— 不对等（家人）。一端定规则（guardian），一端执行（ward）。

    历史包袱：owner_id / subject_type / subject_id 三列保留为「主参与方」的冗余字段，
    只为兼容旧查询与迁移，判断权限一律走 BondMember，不要再看这三列。

    state：pending（等对方确认）/ active / rejected / ended。
    """

    __tablename__ = "bond"

    id = Column(Integer, primary_key=True, index=True)
    bond_type = Column(String(20), nullable=False, default="couple", comment="couple/family/friend")
    kind = Column(String(16), nullable=False, default="peer", comment="peer 对等 / guardian 不对等")
    state = Column(String(16), nullable=False, default="active", comment="pending/active/rejected/ended")
    owner_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True, comment="主参与方（兼容字段）")
    subject_type = Column(String(20), nullable=False, default="user", comment="user/child")
    subject_id = Column(Integer, nullable=False, index=True, comment="对端 id（兼容字段）")
    created_by = Column(Integer, ForeignKey("parent_user.id"), nullable=True, comment="发起人")
    merged_into = Column(Integer, nullable=True, comment="对等关系曾双向建两条，合并后指向保留的那条")
    status = Column(Boolean, default=True, comment="是否有效")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class BondMember(Base):
    """关系成员：一段关系里的每一个参与账号一行。

    role  peer    对等关系的一端（两端完全相同）
          guardian 不对等关系里定规则的一端
          ward     不对等关系里执行的一端（只有独立账号才有；孩子档案没有账号，不占行）
    state active / pending（已邀请待确认）/ left
    """

    __tablename__ = "bond_member"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    role = Column(String(16), nullable=False, default="peer", comment="peer/guardian/ward")
    state = Column(String(16), nullable=False, default="active", comment="active/pending/left")
    invited_by = Column(Integer, nullable=True)
    joined_at = Column(DateTime, server_default=func.now())

    __table_args__ = (
        UniqueConstraint("bond_id", "user_id", name="uk_bond_member"),
    )


class Commitment(Base):
    """约定：监督方设定，被监督方确认后生效。规则由被监督方在本机执行。"""

    __tablename__ = "commitment"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    creator_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, comment="设定方/监督方")
    title = Column(String(100), nullable=False)
    # JSON 字符串：{"blocked_categories":["social","game"],"daily_minutes":60,"windows":[...],"platform_rules":{...}}
    rules_json = Column(Text, default="{}")
    status = Column(String(20), default="pending", comment="pending/active/ended/rejected")
    # 约定的三种性质：
    #   supervise —— 一方设定、另一方执行（旧的监督型，孩子设备管控走这条）
    #   joint     —— 两个人各自做一半，两边都打卡才算完成（「晚上一起学习」）
    #   solo      —— 只关乎我自己，一个人就能定、一个人就算完成（「晚上跑步」）
    mode = Column(String(16), nullable=False, default="supervise",
                  server_default="supervise", comment="supervise/joint/solo")
    # 共同约定解除要双方同意：先提「想解除」，另一方点头才真的结束。
    end_requested_by = Column(Integer, nullable=True, comment="提出解除的一方")
    end_requested_at = Column(DateTime, nullable=True)
    # 被监督方确认——iOS 审核叙事要求「本人自愿授权」，此字段是可信证据
    accepted = Column(Boolean, default=False)
    accepted_at = Column(DateTime)
    # 位置共享是约定项，不是默认能力：必须写进约定、被监督方确认后才生效。
    # 关闭时对方会收到通知——任何降低透明度的操作都要让对方知道。
    share_location = Column(Boolean, default=False, comment="本期是否开启位置共享")
    # 监督者授权：证据打卡里 AI 判「做到」时自动发虚拟星。时间币仍只能真人发。
    ai_auto_reward = Column(Boolean, default=False, comment="监督者授权 AI 自动发虚拟星")
    start_at = Column(DateTime)
    end_at = Column(DateTime)
    # 按期结算：约定不是永久的，一期跑完就结算，再决定续不续。
    # 期是产品的节奏，不是技术细节——没有期，关系会静默腐烂。
    period_days = Column(Integer, default=7, comment="一期多少天")
    period_start = Column(DateTime, comment="本期开始")
    period_end = Column(DateTime, comment="本期结束")
    round_no = Column(Integer, default=1, comment="第几期")
    settled_at = Column(DateTime, comment="本期结算时间")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class TimeCreditAccount(Base):
    """时间币账户：**一段关系一本账**，不是一个人一本账。

    这是产品的核心设定之一：币只能在发它的那段关系里兑现，关系结束账即清零、带不走。
    所以一个人有三段关系就有三个互不相通的余额，谁也不能拿别处攒的币来这里花。
    """

    __tablename__ = "time_credit_account"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=True, index=True, comment="所属关系")
    # 兼容字段：冗余记录对端，便于旧查询
    subject_type = Column(String(20), nullable=False, default="user", comment="user/child")
    subject_id = Column(Integer, nullable=False)
    balance = Column(Integer, default=0, comment="可用时间币（分钟）")
    total_earned = Column(Integer, default=0, comment="累计获得")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class TimeCreditFlow(Base):
    """时间币流水：每一笔收支可追溯。"""

    __tablename__ = "time_credit_flow"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=True, index=True, comment="所属关系")
    subject_type = Column(String(20), nullable=False, default="user")
    subject_id = Column(Integer, nullable=False, index=True)
    change_amount = Column(Integer, nullable=False, comment="正数为入账，负数为支出")
    balance_before = Column(Integer, nullable=False)
    balance_after = Column(Integer, nullable=False)
    change_type = Column(String(30), nullable=False, comment="focus/grant/redeem/adjust/refund/expire")
    ref_type = Column(String(30), comment="tomato/commitment/redemption")
    ref_id = Column(Integer)
    description = Column(String(255))
    created_at = Column(DateTime, server_default=func.now(), index=True)


class BondEvent(Base):
    """见证事件：承诺状态变化与异常。监督方看到的是状态证据，不是使用明细。"""

    __tablename__ = "bond_event"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    commitment_id = Column(Integer, ForeignKey("commitment.id"), index=True)
    event_type = Column(
        String(30),
        nullable=False,
        comment="grant/revoke/service_off/uninstall/login/logout/breach/fulfill/expire",
    )
    actor_type = Column(String(20), default="subject", comment="subject/owner/system")
    # JSON 字符串：不上传 App 名称与使用时长，只放状态证据（如 {"platform":"ios"}）
    detail_json = Column(Text, default="{}")
    notified = Column(Boolean, default=False, comment="是否已推送给监督方")
    created_at = Column(DateTime, server_default=func.now(), index=True)


class DeviceToken(Base):
    """推送设备登记：WebSocket 之外的 APNs / 厂商推送预留。

    只存平台与 token，不存设备标识、位置等隐私信息。
    """

    __tablename__ = "device_token"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    platform = Column(String(10), nullable=False, comment="ios/android")
    token = Column(String(512), nullable=False, index=True, comment="APNs 或厂商推送 token")
    # 最近一次心跳时间：服务端据此推断「长期离线/疑似卸载」。只存时间，不含位置或设备标识。
    last_seen_at = Column(DateTime, server_default=func.now(), comment="最近心跳时间")
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class CommitmentCheck(Base):
    """约定的每日打卡：谁、哪一天、在哪条约定上做到了。

    actor 与 BondEvent.actor_type 同一套写法（user:12 / child:5 / guardian:12），
    这样结算读事件时天然对得上。共同约定两个人各占一行，
    「两个人都做了」就是今天这一行出现了两次、且 actor 不同。
    """

    __tablename__ = "commitment_check"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    commitment_id = Column(Integer, ForeignKey("commitment.id"), nullable=False, index=True)
    actor = Column(String(32), nullable=False, comment="user:12 / child:5 / guardian:12")
    actor_name = Column(String(50), nullable=True)
    check_date = Column(DateTime, nullable=False, comment="哪一天（取当天 0 点）")
    note = Column(String(200), nullable=True)
    created_at = Column(DateTime, server_default=func.now())

    __table_args__ = (
        UniqueConstraint("commitment_id", "actor", "check_date", name="uk_check_actor_day"),
    )


class Redemption(Base):
    """兑换：被监督方申请，监督方批准并兑现。时间币不转账，只流转批准权。"""

    __tablename__ = "redemption"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    subject_type = Column(String(20), nullable=False, default="user")
    subject_id = Column(Integer, nullable=False, index=True)
    requester_id = Column(Integer, ForeignKey("parent_user.id"), nullable=True, comment="申请人账号")
    credit_amount = Column(Integer, nullable=False, comment="消耗时间币")
    reward_type = Column(String(30), default="virtual", comment="virtual/real，预留现实约定")
    # JSON 字符串：virtual 时放解锁时长与类别，real 时放约定描述
    reward_json = Column(Text, default="{}")
    status = Column(String(20), default="pending", comment="pending/approved/rejected/fulfilled")
    approver_id = Column(Integer, ForeignKey("parent_user.id"), comment="批准方")
    remark = Column(String(255))
    created_at = Column(DateTime, server_default=func.now(), index=True)
    reviewed_at = Column(DateTime)


class BondGuardian(Base):
    """【已废弃，勿写新数据】共同监督者。

    原设计把「第二位监督者」单独放一张表，导致同一条关系里有两处成员来源。
    现已并入 BondMember（role=guardian），这张表只由迁移脚本读一次，写完不再使用。
    """

    __tablename__ = "bond_guardian"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    created_at = Column(DateTime, server_default=func.now())

    __table_args__ = (
        UniqueConstraint("bond_id", "user_id", name="uk_bond_guardian"),
    )


class BondInvite(Base):
    """一次性邀请码：邀请共同监督者，或邀请孩子独立账号加入家庭关系。

    kind=guardian 邀请第二位监督者加入已有关系（bond_id 有值）；
    kind=subject  邀请孩子用自己的账号作为被监督方（target_user_id 必须匹配）。
    只存哈希，不存明文；一次有效、限时过期。
    """

    __tablename__ = "bond_invite"

    id = Column(Integer, primary_key=True, index=True)
    code_hash = Column(String(64), nullable=False, index=True)
    kind = Column(String(20), nullable=False, comment="guardian/subject")
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=True)
    target_user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=True,
                            comment="kind=subject 时指定的被邀请账号")
    created_by = Column(Integer, ForeignKey("parent_user.id"), nullable=False)
    expires_at = Column(DateTime, nullable=False)
    used_by = Column(Integer, nullable=True)
    used_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime, server_default=func.now(), index=True)


class BondJournal(Base):
    """记录册的一页：一期结束自动生成。

    刻意以「自动生成」为主——照片、打卡、事件本来就在系统里，一期跑完排成一页，
    用户最多补一句话。不这么设计，做出来一定是个没人写的空册子。
    """

    __tablename__ = "bond_journal"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    commitment_id = Column(Integer, ForeignKey("commitment.id"), nullable=True, index=True)
    round_no = Column(Integer, default=1)
    title = Column(String(100), comment="那一期的约定标题")
    period_start = Column(DateTime)
    period_end = Column(DateTime)
    total_days = Column(Integer, default=0)
    owner_days = Column(Integer, default=0, comment="定规则一侧做到的天数")
    ward_days = Column(Integer, default=0, comment="执行一侧做到的天数")
    passed = Column(Boolean, default=False, comment="双方是否都达标")
    credit_minutes = Column(Integer, default=0, comment="本期结算入账时间币")
    # JSON：{"photos":[...],"quotes":[...],"checks":[...]}，全部来自已有数据，不额外采集
    summary_json = Column(Text, default="{}")
    note = Column(String(200), comment="用户补的一句话，可空")
    created_at = Column(DateTime, server_default=func.now())


class DeviceCode(Base):
    """设备授权码：家长在自己手机生成，孩子在孩子手机上输入即可进入小孩视图。

    这条路径的意义是：孩子不需要有账号，家长也不需要交出密码。
    码只存哈希、10 分钟有效、用一次就废。
    """

    __tablename__ = "device_code"

    id = Column(Integer, primary_key=True, index=True)
    code_hash = Column(String(64), nullable=False, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
    created_by = Column(Integer, ForeignKey("parent_user.id"), nullable=False)
    expires_at = Column(DateTime, nullable=False)
    used_at = Column(DateTime, nullable=True)
    used_device = Column(String(80), comment="激活设备标识，只用于排他，不做追踪")
    created_at = Column(DateTime, server_default=func.now(), index=True)


class BondDevice(Base):
    """一段关系里某个成员那台手机的状态：最后连上时间 + 最后上报的位置。

    不叫 ChildDevice 了：对等关系里 A、B 互为监督者，两个人都要上报自己的坐标，
    也都要看对方的。归属用 (bond_id, member_user_id) 唯一定位；
    child_id 是老数据兼容列——孩子档案没有账号，只能靠它认人。

    last_seen_at 只用于「失联告知」——分不出卸载、关机、没网、手机丢了，
    所以文案只说「这台设备几天没连上」，不指控。
    """

    __tablename__ = "bond_device"

    id = Column(Integer, primary_key=True, index=True)
    bond_id = Column(Integer, ForeignKey("bond.id"), nullable=False, index=True)
    member_user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=True, index=True,
                            comment="对等关系/独立账号的成员；孩子档案为 NULL")
    child_id = Column(Integer, nullable=True, index=True, comment="兼容旧数据：孩子档案 id")
    device_label = Column(String(60), comment="给对方看的名字，如「小雨的手机」")
    last_seen_at = Column(DateTime, server_default=func.now())
    last_lat = Column(DECIMAL(10, 7))
    last_lng = Column(DECIMAL(10, 7))
    last_location_text = Column(String(120), comment="逆地理后的地址，服务端只留最新一条")
    location_at = Column(DateTime)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    __table_args__ = (
        UniqueConstraint("bond_id", "member_user_id", name="uk_bond_device_member"),
    )


# 旧表名保留为别名，迁移脚本和旧测试可能还引用 ChildDevice
ChildDevice = BondDevice


class CoachRedemption(Base):
    """AI 教练模式下的兑换：自己申请、教练批准，但必须过 24 小时冷静期。

    AI 批得比真人还严，这个设定才立得住。冷静期里可以撤销。
    """

    __tablename__ = "coach_redemption"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    minutes = Column(Integer, nullable=False, comment="申请兑换的娱乐时长（分钟）")
    reward = Column(String(120), comment="想换什么")
    status = Column(String(20), default="cooling", comment="cooling/approved/rejected/cancelled")
    cooling_until = Column(DateTime, nullable=False, comment="冷静期结束才可确认")
    decided_at = Column(DateTime)
    created_at = Column(DateTime, server_default=func.now(), index=True)


class CoachPersona(Base):
    """DIY 出来的教练：一个人可以有几个，各管各的目标。

    督促方式是开关，不是承诺——系统分不出用户有没有真的看到通知，
    所以只记录「开了什么」，不统计「督促成功几次」。
    """

    __tablename__ = "coach_persona"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    name = Column(String(40), nullable=False, comment="给教练起的名字")
    style = Column(String(20), default="steady", comment="steady/strict/gentle 风格")
    focus = Column(String(80), comment="关注领域，如读书、健身")
    avatar = Column(String(20), default="coach", comment="头像标识，前端映射")
    # 督促方式：能申请的权限都给开关，用不用由用户决定
    nudge_in_app = Column(Boolean, default=True, comment="打开 App 时问一句")
    nudge_push = Column(Boolean, default=False, comment="系统通知到点提醒")
    nudge_voice = Column(Boolean, default=False, comment="语音播报")
    nudge_photo = Column(Boolean, default=False, comment="拍照验证")
    nudge_location = Column(Boolean, default=False, comment="位置验证")
    nudge_streak = Column(Boolean, default=True, comment="断签追问")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class CoachGoal(Base):
    """和教练聊出来的目标：对话之后落成一条具体的、可判断的事。"""

    __tablename__ = "coach_goal"

    id = Column(Integer, primary_key=True, index=True)
    persona_id = Column(Integer, ForeignKey("coach_persona.id"), nullable=False, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    title = Column(String(120), nullable=False)
    criteria = Column(String(300), comment="怎样算做到，用户自己认")
    status = Column(String(20), default="active", comment="active/done/paused")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())


class CoachPlan(Base):
    """教练安排的事：一个人的自律不需要关系，但也需要「今天做什么」。

    只存当天，不做长期任务系统——教练的价值是让今天有具体的事，
    而不是再长出一套待办清单。
    """

    __tablename__ = "coach_plan"

    id = Column(Integer, primary_key=True, index=True)
    user_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    persona_id = Column(Integer, ForeignKey("coach_persona.id"), nullable=True, index=True)
    day = Column(String(10), nullable=False, index=True, comment="YYYY-MM-DD")
    title = Column(String(120), nullable=False)
    done = Column(Boolean, default=False)
    created_at = Column(DateTime, server_default=func.now())
