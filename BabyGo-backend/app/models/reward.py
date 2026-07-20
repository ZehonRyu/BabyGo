from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL, Text
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base

class RewardConfig(Base):
    __tablename__ = "reward_config"
    
    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    reward_name = Column(String(100), nullable=False)
    required_score = Column(DECIMAL(10, 2), nullable=False)
    description = Column(Text)
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    
    parent = relationship("ParentUser")
    
    def __repr__(self):
        return f"<RewardConfig(id={self.id}, reward_name={self.reward_name})>"

class RewardExchange(Base):
    __tablename__ = "reward_exchange"
    
    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
    reward_id = Column(Integer, ForeignKey("reward_config.id"), nullable=False, index=True)
    status = Column(Integer, default=1)
    apply_time = Column(DateTime, server_default=func.now())
    approve_time = Column(DateTime)
    remark = Column(Text)
    
    child = relationship("ChildInfo")
    reward = relationship("RewardConfig")
    
    def __repr__(self):
        return f"<RewardExchange(id={self.id}, child_id={self.child_id}, status={self.status})>"

class ScoreFlow(Base):
    __tablename__ = "score_flow"
    
    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
    change_type = Column(String(30), nullable=False)
    change_amount = Column(DECIMAL(10, 2), nullable=False)
    balance_before = Column(DECIMAL(10, 2), nullable=False)
    balance_after = Column(DECIMAL(10, 2), nullable=False)
    related_type = Column(String(30))
    related_id = Column(Integer)
    description = Column(String(500))
    created_at = Column(DateTime, server_default=func.now())
    
    child = relationship("ChildInfo")
    
    def __repr__(self):
        return f"<ScoreFlow(id={self.id}, child_id={self.child_id}, amount={self.change_amount})>"
