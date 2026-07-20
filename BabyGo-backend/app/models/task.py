from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL, Text
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class TaskConfig(Base):
    __tablename__ = "task_config"
    
    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), index=True)
    task_name = Column(String(100), nullable=False)
    task_type = Column(String(30), nullable=False)
    cycle_type = Column(String(20), default="daily")
    reward_score = Column(DECIMAL(10, 2), default=0.00)
    penalty_score = Column(DECIMAL(10, 2), default=0.00)
    description = Column(Text)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    parent = relationship("ParentUser")
    child = relationship("ChildInfo")
    
    def __repr__(self):
        return f"<TaskConfig(id={self.id}, task_name={self.task_name})>"

class DailyCheckRecord(Base):
    __tablename__ = "daily_check_record"
    
    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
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
    created_at = Column(DateTime, server_default=func.now())
    
    child = relationship("ChildInfo")
    task = relationship("TaskConfig")
    
    def __repr__(self):
        return f"<DailyCheckRecord(id={self.id}, child_id={self.child_id})>"
