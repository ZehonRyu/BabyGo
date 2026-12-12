"""目标：一句「为什么」+ 一个可判断的标准 + 一段期限。

这是全系统唯一的「目标」概念。以前给孩子设目标是 task_config（填表建任务），
跟教练聊出来的目标是 coach_goal（一句文本，没有执行体），两套互不相通。
现在收成一层：

    Goal（为什么、怎么算做到、到什么时候）
      └─ TaskConfig（goal_id 指回来）= 今天要做的那件事
           └─ DailyCheckRecord = 到底做没做

打卡、番茄、星星、统计都不用改，只是每件多挂一个目标。
"""
from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey
from sqlalchemy.sql import func

from app.db.session import Base


class Goal(Base):
    __tablename__ = "goal"

    id = Column(Integer, primary_key=True, index=True)
    owner_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    # 主体：user=本人/搭档，child=孩子档案
    subject_type = Column(String(16), default="user", nullable=False, index=True)
    subject_id = Column(Integer, nullable=False, index=True)
    title = Column(String(120), nullable=False)
    why = Column(String(200), comment="为什么做。孩子端也能看到，别写成命令")
    kind = Column(String(20), default="check", comment="check 打卡 / focus 专注")
    daily_target = Column(Integer, default=1, comment="每天/每次的目标值")
    unit = Column(String(20), default="次")
    times_per_week = Column(Integer, default=7, comment="每周几次，7=每天")
    period_days = Column(Integer, default=7, comment="这一期多少天")
    reward_score = Column(Integer, default=0, comment="完成一期给的星星，只引用现有额度")
    status = Column(String(20), default="pending", index=True,
                    comment="pending 等确认 / active 进行中 / done 达成 / rejected 被拒 / paused 暂停")
    confirm_mode = Column(String(10), default="self", comment="self 本人确认 / child 孩子点头")
    ai_auto_reward = Column(Boolean, default=False, comment="监督者授权 AI 对证据打卡自动发星")
    confirmed_at = Column(DateTime)
    start_at = Column(DateTime)
    end_at = Column(DateTime)
    source = Column(String(10), default="ai", comment="ai 对话 / manual 手填 / migrated 老任务升格")
    persona_id = Column(Integer, nullable=True, comment="哪个教练聊出来的")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    def __repr__(self):
        return f"<Goal(id={self.id}, title={self.title}, status={self.status})>"
