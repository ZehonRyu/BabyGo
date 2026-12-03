from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime

class RewardConfigCreate(BaseModel):
    reward_name: str = Field(..., min_length=1, max_length=100)
    required_score: float = Field(..., ge=0)
    description: Optional[str] = None

class RewardConfigUpdate(BaseModel):
    reward_name: Optional[str] = None
    required_score: Optional[float] = None
    description: Optional[str] = None
    is_active: Optional[bool] = None

class RewardConfigResponse(BaseModel):
    id: int
    parent_id: int
    reward_name: str
    required_score: float
    description: Optional[str]
    is_active: bool
    created_at: datetime
    
    class Config:
        from_attributes = True

class RewardExchangeCreate(BaseModel):
    child_id: int
    reward_id: int

class RewardExchangeUpdate(BaseModel):
    status: int
    remark: Optional[str] = None

class RewardExchangeResponse(BaseModel):
    id: int
    child_id: int
    child_name: str = ""
    child_avatar: Optional[str] = None
    reward_id: int
    reward_name: str
    required_score: float
    status: int
    apply_time: datetime
    approve_time: Optional[datetime]
    remark: Optional[str]
    
    class Config:
        from_attributes = True

class ScoreFlowResponse(BaseModel):
    id: int
    child_id: int
    change_type: str
    change_amount: float
    balance_before: float
    balance_after: float
    related_type: Optional[str]
    related_id: Optional[int]
    description: Optional[str]
    created_at: datetime
    
    class Config:
        from_attributes = True
