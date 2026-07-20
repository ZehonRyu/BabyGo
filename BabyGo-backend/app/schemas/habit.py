import json
from typing import Optional, List, Dict
from pydantic import BaseModel, Field


class HabitSettingUpdate(BaseModel):
    enabled_types: Optional[List[str]] = None
    daily_goal: Optional[int] = Field(None, ge=1, le=20)
    daily_limits: Optional[Dict[str, int]] = None
    encouragement: Optional[str] = Field(None, max_length=200)
    allow_kid_note: Optional[bool] = None
    require_review: Optional[bool] = None


class HabitSettingResponse(BaseModel):
    id: int
    child_id: int
    parent_id: int
    enabled_types: List[str]
    daily_goal: int
    daily_limits: Dict[str, int]
    encouragement: str
    allow_kid_note: bool
    require_review: bool = False

    class Config:
        from_attributes = True


class SystemConfigItem(BaseModel):
    key: str
    value: str
    description: Optional[str] = None


class SystemConfigUpdate(BaseModel):
    items: List[SystemConfigItem]


def parse_json_list(raw: str, default: list) -> list:
    try:
        data = json.loads(raw or "[]")
        return data if isinstance(data, list) else default
    except Exception:
        return default


def parse_json_dict(raw: str, default: dict) -> dict:
    try:
        data = json.loads(raw or "{}")
        return data if isinstance(data, dict) else default
    except Exception:
        return default
