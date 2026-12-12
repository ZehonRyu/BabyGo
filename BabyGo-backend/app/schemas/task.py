from pydantic import BaseModel, Field
from typing import Optional, List
from datetime import datetime

class TaskConfigCreate(BaseModel):
    child_id: Optional[int] = None
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    task_name: str = Field(..., min_length=1, max_length=100)
    task_type: Optional[str] = "check"
    cycle_type: Optional[str] = "daily"
    reward_score: Optional[float] = 0.0
    penalty_score: Optional[float] = 0.0
    description: Optional[str] = None
    
    score: Optional[float] = None
    frequency_type: Optional[str] = None
    daily_limit: Optional[int] = None
    
    class Config:
        populate_by_name = True

class TaskConfigUpdate(BaseModel):
    task_name: Optional[str] = None
    task_type: Optional[str] = None
    cycle_type: Optional[str] = None
    reward_score: Optional[float] = None
    penalty_score: Optional[float] = None
    description: Optional[str] = None
    is_active: Optional[bool] = None

class TaskConfigResponse(BaseModel):
    id: int
    parent_id: int
    child_id: Optional[int]
    subject_type: str = "child"
    subject_id: Optional[int] = None
    task_name: str
    task_type: str
    cycle_type: str
    reward_score: float
    penalty_score: float
    description: Optional[str]
    is_active: bool
    created_at: datetime
    
    class Config:
        from_attributes = True

class DailyCheckRecordCreate(BaseModel):
    child_id: Optional[int] = None
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    task_id: Optional[int] = None
    check_type: str = Field(..., min_length=1, max_length=30)
    content: Optional[str] = None
    image_urls: Optional[List[str]] = None

class DailyCheckRecordResponse(BaseModel):
    id: int
    child_id: Optional[int] = None
    subject_type: str = "child"
    subject_id: Optional[int] = None
    task_id: Optional[int]
    check_type: str
    content: Optional[str]
    image_urls: Optional[str]
    check_time: datetime
    score_change: float
    review_status: int = 0
    pending_score: float = 0
    parent_comment: Optional[str] = None
    is_synced: bool
    # 证据打卡字段；老记录用默认值
    evidence_kind: Optional[str] = None
    goal_id: Optional[int] = None
    commitment_id: Optional[int] = None
    promise_text: Optional[str] = None
    supervisor_type: Optional[str] = None
    supervisor_id: Optional[int] = None
    ai_status: str = "none"
    ai_confidence: float = 0
    ai_reason: Optional[str] = None
    reward_kind: str = "none"
    auto_reward: bool = False
    reviewer_id: Optional[int] = None
    reviewed_at: Optional[datetime] = None
    created_at: datetime
    
    class Config:
        from_attributes = True
