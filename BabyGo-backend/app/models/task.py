from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL, Text
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class TaskConfig(Base):
    __tablename__ = "task_config"

    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    child_id = Column(Integer, index=True)
    # 统一主体：user=账号本人/搭档，child=孩子档案。child_id 仅留作老数据兼容。
    subject_type = Column(String(16), default="child", nullable=False, index=True)
    subject_id = Column(Integer, nullable=False, index=True)
    task_name = Column(String(100), nullable=False)
    task_type = Column(String(30), nullable=False)
    # 挂在哪个目标下。为空表示老数据（迁移时会被升格补上）
    goal_id = Column(Integer, index=True)
    cycle_type = Column(String(20), default="daily")
    reward_score = Column(DECIMAL(10, 2), default=0.00)
    penalty_score = Column(DECIMAL(10, 2), default=0.00)
    description = Column(Text)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    parent = relationship("ParentUser")
    child = relationship("ChildInfo", primaryjoin="TaskConfig.child_id == ChildInfo.id",
                         foreign_keys="TaskConfig.child_id")
    
    def __repr__(self):
        return f"<TaskConfig(id={self.id}, task_name={self.task_name})>"

class DailyCheckRecord(Base):
    __tablename__ = "daily_check_record"

    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, index=True)
    subject_type = Column(String(16), default="child", nullable=False, index=True)
    subject_id = Column(Integer, nullable=False, index=True)
    task_id = Column(Integer, ForeignKey("task_config.id"), index=True)
    check_type = Column(String(30), nullable=False)
    content = Column(Text)
    image_urls = Column(String(1000))
    check_time = Column(DateTime, server_default=func.now())
    score_change = Column(DECIMAL(10, 2), default=0.00)
    review_status = Column(Integer, default=0)  # 0 auto, 1 pending, 2 approved, 3 rejected
    pending_score = Column(DECIMAL(10, 2), default=0.00)
    parent_comment = Column(String(255))
    is_synced = Column(Boolean, default=True)
    # 证据打卡：照片/自拍 + AI 判定 + 监督者审核。老记录这些列全为空。
    evidence_kind = Column(String(16), comment="photo/selfie/text，普通打卡为空")
    goal_id = Column(Integer, index=True, comment="证据挂靠的目标")
    commitment_id = Column(Integer, index=True, comment="证据挂靠的关系约定")
    promise_text = Column(Text, comment="提交时的承诺快照，之后改目标也不翻旧账")
    supervisor_type = Column(String(16), comment="parent/peer/none")
    supervisor_id = Column(Integer, index=True, comment="谁有权审核这条证据")
    ai_status = Column(String(16), default="none", comment="pass/fail/uncertain/none")
    ai_confidence = Column(DECIMAL(5, 2), default=0)
    ai_reason = Column(String(500))
    reward_kind = Column(String(20), default="none", comment="child_star/virtual_star/none")
    auto_reward = Column(Boolean, default=False, comment="监督者已授权 AI 自动发奖")
    reviewer_id = Column(Integer)
    reviewed_at = Column(DateTime)
    created_at = Column(DateTime, server_default=func.now())
    
    child = relationship("ChildInfo", primaryjoin="DailyCheckRecord.child_id == ChildInfo.id",
                         foreign_keys="DailyCheckRecord.child_id")
    task = relationship("TaskConfig")
    
    def __repr__(self):
        return f"<DailyCheckRecord(id={self.id}, child_id={self.child_id})>"
