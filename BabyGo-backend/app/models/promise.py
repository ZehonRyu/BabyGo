from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, Text
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class PromiseRecord(Base):
    __tablename__ = "promise_record"
    
    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
    title = Column(String(200), nullable=False)
    content = Column(Text, nullable=False)
    reward_rule = Column(Text)
    penalty_rule = Column(Text)
    signature_image = Column(String(500))
    status = Column(Integer, default=1)
    kid_accepted = Column(Boolean, default=False)
    kid_accepted_at = Column(DateTime)
    start_date = Column(DateTime)
    end_date = Column(DateTime)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    parent = relationship("ParentUser")
    child = relationship("ChildInfo")
    
    def __repr__(self):
        return f"<PromiseRecord(id={self.id}, title={self.title})>"
