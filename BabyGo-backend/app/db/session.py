from sqlalchemy import create_engine, event
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker
from app.core.config import settings


def _ensure_charset(url: str) -> str:
    if "charset=" in url:
        return url
    sep = "&" if "?" in url else "?"
    return f"{url}{sep}charset=utf8mb4"


engine = create_engine(
    _ensure_charset(settings.DATABASE_URL),
    pool_pre_ping=True,
    pool_size=20,
    max_overflow=50,
)


@event.listens_for(engine, "connect")
def _set_utf8mb4(dbapi_conn, connection_record):
    cursor = dbapi_conn.cursor()
    cursor.execute("SET NAMES utf8mb4")
    cursor.close()


SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
