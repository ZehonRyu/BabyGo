from sqlalchemy import Column, Integer, String, DateTime, Boolean, Text, DECIMAL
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
    # 仅被监督账号：孩子用自己手机号注册后，作为家庭关系被监督方绑定即置 True。
    # 此类账号只能确认承诺、上报状态、申请兑换，不能建儿童档案、不能监督他人、不能发时间币。
    supervised_only = Column(Boolean, default=False, nullable=False, server_default="0",
                             comment="仅被监督账号，不能行使家长权限")
    # 大人也有星星：一起自律里每人各攒一份，约定打卡才长。
    # 与孩子的 available_score 同语义（可用 / 累计），只是不做兑换。
    available_score = Column(DECIMAL(10, 2), nullable=False, default=0, server_default="0",
                             comment="可用星星")
    total_score = Column(DECIMAL(10, 2), nullable=False, default=0, server_default="0",
                         comment="累计获得的星星")
    created_at = Column(DateTime, server_default=func.now())
    updated_at = Column(DateTime, server_default=func.now(), onupdate=func.now())
    last_login_at = Column(DateTime)
    
    def __repr__(self):
        return f"<ParentUser(id={self.id}, phone={self.phone})>"
