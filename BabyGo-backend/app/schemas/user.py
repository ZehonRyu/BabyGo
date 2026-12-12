from pydantic import BaseModel, Field
from typing import Optional, Any
from datetime import datetime

class ParentUserCreate(BaseModel):
    phone: str = Field(..., min_length=11, max_length=11)
    password: str = Field(..., min_length=6)
    nickname: Optional[str] = None
    # 短信验证码：开发阶段默认 123456，接入真实短信后由服务端下发
    code: Optional[str] = Field(None, max_length=8)

class ParentUserLogin(BaseModel):
    phone: str = Field(..., min_length=11, max_length=11)
    password: str = Field(..., min_length=6)
    code: Optional[str] = Field(None, max_length=8)

class SmsCodeRequest(BaseModel):
    phone: str = Field(..., min_length=11, max_length=11)
    purpose: str = Field("login", pattern="^(login|register|reset)$")

class ParentUserResponse(BaseModel):
    id: int
    phone: str
    nickname: str
    avatar_url: Optional[str]
    is_admin: bool
    # 仅被监督账号：孩子用自己手机号注册后被家庭关系绑定，只能进入孩子端
    supervised_only: bool = False
    created_at: datetime
    
    class Config:
        from_attributes = True

class TokenResponse(BaseModel):
    access_token: str
    refresh_token: Optional[str] = None
    token_type: str = "bearer"
    expires_in: int = 7200  # seconds
    session_role: str = "parent"
    session_child_id: Optional[int] = None
    user: ParentUserResponse


class RefreshTokenRequest(BaseModel):
    refresh_token: str


class VerifyPasswordRequest(BaseModel):
    password: str = Field(..., min_length=6)


class UserUpdateRequest(BaseModel):
    nickname: Optional[str] = Field(None, max_length=50)
    avatar_url: Optional[str] = Field(None, max_length=500)


class EnterKidSessionRequest(BaseModel):
    child_id: int


class DeleteAccountRequest(BaseModel):
    password: str = Field(..., min_length=6)
