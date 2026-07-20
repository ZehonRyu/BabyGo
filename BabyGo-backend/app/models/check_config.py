from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, DECIMAL
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base


class CheckRewardConfig(Base):
    """打卡奖励配置表 - 家长为每种打卡类型配置奖励星星数"""
    __tablename__ = "check_reward_config"

    id = Column(Integer, primary_key=True, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    check_type = Column(String(30), nullable=False, comment="打卡类型: homework/snack/mood/companion")
    reward_score = Column(DECIMAL(10, 2), default=1.00, comment="奖励星星数")
    is_active = Column(Boolean, default=True)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    parent = relationship("ParentUser")

    def __repr__(self):
        return f"<CheckRewardConfig(id={self.id}, type={self.check_type}, score={self.reward_score})>"
