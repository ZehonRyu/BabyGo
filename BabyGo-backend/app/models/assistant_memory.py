from sqlalchemy import Column, Integer, DateTime, ForeignKey, JSON
from sqlalchemy.sql import func
from app.db.session import Base


class AssistantMemory(Base):
    """小星按家长隔离的持久记忆：最近对话、纠正别名、上次孩子。"""

    __tablename__ = "assistant_memory"

    parent_id = Column(Integer, ForeignKey("parent_user.id", ondelete="CASCADE"), primary_key=True)
    recent = Column(JSON, nullable=False, default=list)
    aliases = Column(JSON, nullable=False, default=dict)
    last_child_id = Column(Integer, nullable=True)
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
