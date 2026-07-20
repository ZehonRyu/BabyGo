from sqlalchemy import Column, Integer, String, DateTime, Boolean, Text
from sqlalchemy.sql import func
from app.db.session import Base

class ParentUser(Base):
    __tablename__ = "parent_user"
    
    id = Column(Integer, primary_key=True, index=True)
    phone = Column(String(20), unique=True, nullable=False, index=True)
    password_hash = Column(String(255), nullable=False)
    nickname = Column(String(50), default="家长")
    avatar_url = Column(String(500))
    openid = Column(String(100), unique=True)
    status = Column(Boolean, default=True)
    is_admin = Column(Boolean, default=False)
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    last_login_at = Column(DateTime)
    
    def __repr__(self):
        return f"<ParentUser(id={self.id}, phone={self.phone})>"
