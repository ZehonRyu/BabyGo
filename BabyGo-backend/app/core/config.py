from pydantic_settings import BaseSettings
from typing import Optional

class Settings(BaseSettings):
    APP_ENV: str = "development"
    DATABASE_URL: str
    REDIS_URL: str
    JWT_SECRET_KEY: str
    JWT_ALGORITHM: str = "HS256"
    JWT_ACCESS_TOKEN_EXPIRE_MINUTES: int = 120  # 2 小时，配合 refresh
    JWT_REFRESH_TOKEN_EXPIRE_DAYS: int = 30
    
    SMS_ACCESS_KEY: Optional[str] = None
    SMS_ACCESS_SECRET: Optional[str] = None
    
    COS_SECRET_ID: Optional[str] = None
    COS_SECRET_KEY: Optional[str] = None
    COS_BUCKET: Optional[str] = None
    COS_REGION: Optional[str] = None
    
    JPUSH_APP_KEY: Optional[str] = None
    JPUSH_MASTER_SECRET: Optional[str] = None
    
    CONTENT_SECURITY_ACCESS_KEY: Optional[str] = None
    CONTENT_SECURITY_SECRET: Optional[str] = None

    # 语音助手（单轮指令解析）
    AI_BASE_URL: str = "https://api.initapi.ai"
    AI_API_KEY: Optional[str] = None
    AI_MODEL: str = "deepseek-v4-pro"
    AI_TIMEOUT_SECONDS: int = 10

    LOG_LEVEL: str = "INFO"
    
    class Config:
        env_file = ".env"

settings = Settings()
