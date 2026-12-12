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
    # 短信验证码：尚未接入真实短信通道时，开发模式固定放行 SMS_DEV_CODE
    SMS_DEV_MODE: bool = True
    SMS_DEV_CODE: str = "123456"
    SMS_CODE_TTL_SECONDS: int = 300          # 验证码有效期 5 分钟
    SMS_SEND_INTERVAL_SECONDS: int = 60       # 同一手机号发送间隔
    SMS_DAILY_LIMIT: int = 10                 # 同一手机号每日上限
    SMS_MAX_ATTEMPTS: int = 5                 # 单个验证码最多尝试次数
    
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
    AI_MODEL: str = "deepseek-flash"
    AI_TIMEOUT_SECONDS: int = 10
    # openai / anthropic / auto（auto 会先试 chat/completions，失败再试 messages）
    AI_API_STYLE: str = "auto"
    # 看图模型：不配就用 AI_MODEL。判定照片证据时用它，发不了图则落「不确定」
    AI_VISION_MODEL: Optional[str] = None
    # 监督者授权后，AI 自动发星的最低置信度
    AI_EVIDENCE_AUTO_THRESHOLD: float = 0.75

    # 局域网自动发现（App 广播 → 后端应答 API 地址）
    DISCOVERY_ENABLED: bool = True
    DISCOVERY_PORT: int = 52416
    DISCOVERY_API_PORT: int = 8000

    # 系统级推送（App 被杀后仍能收到异常事件）
    # Android: 极光推送 JPUSH_APP_KEY / JPUSH_MASTER_SECRET（上面已有）
    # iOS: APNs token 认证需要 .p8 私钥路径 + KEY_ID + TEAM_ID + BUNDLE_ID
    APNS_ENABLED: bool = False
    APNS_KEY_PATH: Optional[str] = None      # .p8 文件路径
    APNS_KEY_ID: Optional[str] = None
    APNS_TEAM_ID: Optional[str] = None
    APNS_BUNDLE_ID: Optional[str] = None
    APNS_SANDBOX: bool = True                # 开发阶段用 sandbox，上架改 False
    JPUSH_ENABLED: bool = False

    # 设备离线推断：超过该小时数无心跳且名下有 active 承诺 → 记 uninstall/离线事件
    DEVICE_OFFLINE_HOURS: int = 24
    # 心跳巡检周期（秒）
    DEVICE_MONITOR_INTERVAL: int = 600

    LOG_LEVEL: str = "INFO"

    class Config:
        env_file = ".env"

settings = Settings()
