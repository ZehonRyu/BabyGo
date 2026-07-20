from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class ChildInfo(Base):
    __tablename__ = "child_info"
    
    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    name = Column(String(50), nullable=False)
    age = Column(Integer)
    avatar_url = Column(String(500))
    available_score = Column(DECIMAL(10, 2), default=0.00)
    total_score = Column(DECIMAL(10, 2), default=0.00)
    gender = Column(String(10), nullable=True)  # male/female/other
    status = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    parent = relationship("ParentUser")
    
    def __repr__(self):
        return f"<ChildInfo(id={self.id}, name={self.name}, parent_id={self.parent_id})>"
