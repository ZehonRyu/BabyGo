from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime


class CheckRewardConfigCreate(BaseModel):
    check_type: str = Field(..., min_length=1, max_length=30, description="打卡类型")
    reward_score: float = Field(..., ge=0, description="奖励星星数")


class CheckRewardConfigUpdate(BaseModel):
    reward_score: Optional[float] = Field(None, ge=0)
    is_active: Optional[bool] = None


class CheckRewardConfigResponse(BaseModel):
    id: int
    parent_id: int
    check_type: str
    reward_score: float
    is_active: bool
    created_at: datetime
    updated_at: datetime

    class Config:
        from_attributes = True
