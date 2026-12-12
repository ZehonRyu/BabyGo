from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class TomatoFocusRecord(Base):
    __tablename__ = "tomato_focus_record"
    
    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, index=True)
    subject_type = Column(String(16), default="child", nullable=False, index=True)
    subject_id = Column(Integer, nullable=False, index=True)
    task_id = Column(Integer, ForeignKey("task_config.id"), index=True)
    start_time = Column(DateTime, nullable=False)
    plan_end_time = Column(DateTime, nullable=False)
    real_end_time = Column(DateTime)
    focus_status = Column(Integer, default=1)
    score = Column(DECIMAL(10, 2), default=0.00)
    device_type = Column(String(20))
    lock_status = Column(Boolean, default=False)
    is_synced = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    child = relationship("ChildInfo", primaryjoin="TomatoFocusRecord.child_id == ChildInfo.id",
                         foreign_keys="TomatoFocusRecord.child_id")
    task = relationship("TaskConfig")
    
    def __repr__(self):
        return f"<TomatoFocusRecord(id={self.id}, child_id={self.child_id}, status={self.focus_status})>"
