from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime

class TomatoFocusCreate(BaseModel):
    child_id: Optional[int] = None
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    task_id: Optional[int] = None
    plan_duration_minutes: int = Field(..., ge=5, le=120)
    device_type: str = Field(..., min_length=1, max_length=20)

class TomatoFocusUpdate(BaseModel):
    real_end_time: Optional[datetime] = None
    focus_status: Optional[int] = None
    score: Optional[float] = None
    lock_status: Optional[bool] = None

class TomatoFocusResponse(BaseModel):
    id: int
    child_id: Optional[int] = None
    subject_type: str = "child"
    subject_id: Optional[int] = None
    task_id: Optional[int]
    start_time: datetime
    plan_end_time: datetime
    real_end_time: Optional[datetime]
    focus_status: int
    score: float
    device_type: str
    lock_status: bool
    is_synced: bool
    created_at: datetime
    
    class Config:
        from_attributes = True

class TomatoRemoteStop(BaseModel):
    tomato_id: int

class TomatoStatusResponse(BaseModel):
    active: bool = True
    tomato_id: Optional[int] = None
    child_id: Optional[int] = None
    child_name: Optional[str] = None
    task_name: Optional[str] = None
    start_time: Optional[datetime] = None
    plan_end_time: Optional[datetime] = None
    remaining_seconds: int = 0
    focus_status: int = 0
    device_type: Optional[str] = None
    lock_status: bool = False
