from sqlalchemy import Column, Integer, String, DateTime, Boolean, ForeignKey, Text, UniqueConstraint
from sqlalchemy.sql import func
from sqlalchemy.orm import relationship
from app.db.session import Base


class ChildHabitSetting(Base):
    """家长为每个孩子配置的习惯/打卡规则"""
    __tablename__ = "child_habit_setting"
    __table_args__ = (UniqueConstraint("child_id", name="uq_habit_child"),)

    id = Column(Integer, primary_key=True, index=True)
    child_id = Column(Integer, ForeignKey("child_info.id"), nullable=False, index=True)
    parent_id = Column(Integer, ForeignKey("parent_user.id"), nullable=False, index=True)
    # JSON 字符串: ["homework","snack","mood","companion"]
    enabled_types = Column(String(200), default='["homework","snack","mood","companion"]')
    daily_goal = Column(Integer, default=3, comment="每日打卡目标次数")
    # JSON: {"homework":3,"snack":2,"mood":5,"companion":2}
    daily_limits = Column(String(300), default='{"homework":3,"snack":2,"mood":5,"companion":2}')
    encouragement = Column(String(200), default="今天也要做最棒的自己！")
    allow_kid_note = Column(Boolean, default=True, comment="儿童打卡是否可写备注")
    require_review = Column(Boolean, default=False, comment="打卡是否需家长审核后发星")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())

    child = relationship("ChildInfo")
    parent = relationship("ParentUser")


class SystemConfig(Base):
    """运营后台全局配置"""
    __tablename__ = "system_config"

    id = Column(Integer, primary_key=True, index=True)
    key = Column(String(100), unique=True, nullable=False, index=True)
    value = Column(Text, nullable=False)
    description = Column(String(255))
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
