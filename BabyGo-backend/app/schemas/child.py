from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime

class ChildInfoCreate(BaseModel):
    name: str = Field(..., min_length=1, max_length=50)
    age: Optional[int] = None
    gender: Optional[str] = None
    avatar_url: Optional[str] = None

class ChildInfoUpdate(BaseModel):
    name: Optional[str] = None
    age: Optional[int] = None
    gender: Optional[str] = None
    avatar_url: Optional[str] = None

class ChildInfoResponse(BaseModel):
    id: int
    parent_id: int
    name: str
    age: Optional[int]
    gender: Optional[str] = None
    avatar_url: Optional[str]
    available_score: float
    total_score: float
    status: bool
    created_at: datetime
    
    class Config:
        from_attributes = True
