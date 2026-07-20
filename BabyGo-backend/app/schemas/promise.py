from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime

class PromiseRecordCreate(BaseModel):
    child_id: int
    title: str = Field(..., min_length=1, max_length=200)
    content: str = Field(...)
    reward_rule: Optional[str] = None
    penalty_rule: Optional[str] = None
    signature_image: Optional[str] = None
    start_date: Optional[datetime] = None
    end_date: Optional[datetime] = None

class PromiseRecordUpdate(BaseModel):
    title: Optional[str] = None
    content: Optional[str] = None
    reward_rule: Optional[str] = None
    penalty_rule: Optional[str] = None
    signature_image: Optional[str] = None
    status: Optional[int] = None

class PromiseRecordResponse(BaseModel):
    id: int
    parent_id: int
    child_id: int
    title: str
    content: str
    reward_rule: Optional[str]
    penalty_rule: Optional[str]
    signature_image: Optional[str]
    status: int
    kid_accepted: bool = False
    kid_accepted_at: Optional[datetime] = None
    start_date: Optional[datetime]
    end_date: Optional[datetime]
    created_at: datetime
    
    class Config:
        from_attributes = True
