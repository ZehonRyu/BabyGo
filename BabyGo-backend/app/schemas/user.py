from pydantic import BaseModel, Field
from typing import Optional, Any
from datetime import datetime

class ParentUserCreate(BaseModel):
    phone: str = Field(..., min_length=11, max_length=11)
    password: str = Field(..., min_length=6)
    nickname: Optional[str] = None

class ParentUserLogin(BaseModel):
    phone: str = Field(..., min_length=11, max_length=11)
    password: str = Field(..., min_length=6)

class ParentUserResponse(BaseModel):
    id: int
    phone: str
    nickname: str
    avatar_url: Optional[str]
    is_admin: bool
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
