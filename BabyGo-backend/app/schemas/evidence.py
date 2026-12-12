from typing import List, Optional, Literal

from pydantic import BaseModel, Field


class EvidenceCheckCreate(BaseModel):
    """一条证据打卡：照片/自拍 + 一句话 + 它对应的承诺。"""
    child_id: Optional[int] = None
    subject_type: Optional[str] = None
    subject_id: Optional[int] = None
    goal_id: Optional[int] = None
    task_id: Optional[int] = None
    commitment_id: Optional[int] = None
    evidence_kind: str = Field(default="photo", pattern="^(photo|selfie|text)$")
    image_urls: List[str] = Field(default_factory=list)
    content: Optional[str] = Field(default=None, max_length=500)


class EvidenceReview(BaseModel):
    action: str = Field(..., description="approve | reject")
    comment: Optional[str] = Field(default=None, max_length=255)
    score_override: Optional[float] = Field(default=None, ge=0, le=100)


class EvidenceAutoRewardUpdate(BaseModel):
    target_type: Literal["goal", "commitment"]
    target_id: int = Field(..., gt=0)
    enabled: bool = False
