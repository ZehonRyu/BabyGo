"""Ensure an admin account exists for BabyGo-admin login.

Usage:
  python scripts/ensure_admin.py
  python scripts/ensure_admin.py --phone 18900000000 --password 123456
"""
import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "BabyGo-backend"
sys.path.insert(0, str(ROOT))

from dotenv import load_dotenv
load_dotenv(ROOT / ".env")

from app.db.session import SessionLocal
from app.models.user import ParentUser
from app.utils.security import get_password_hash


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--phone", default="18900000000")
    parser.add_argument("--password", default="123456")
    parser.add_argument("--nickname", default="系统管理员")
    args = parser.parse_args()

    db = SessionLocal()
    try:
        user = db.query(ParentUser).filter(ParentUser.phone == args.phone).first()
        if user:
            user.is_admin = True
            user.status = True
            user.password_hash = get_password_hash(args.password)
            user.nickname = args.nickname
            print(f"Updated existing user {args.phone} -> is_admin=True")
        else:
            user = ParentUser(
                phone=args.phone,
                password_hash=get_password_hash(args.password),
                nickname=args.nickname,
                is_admin=True,
                status=True,
            )
            db.add(user)
            print(f"Created admin user {args.phone}")
        db.commit()
        print("OK. Admin login:", args.phone, "/", args.password)
    finally:
        db.close()


if __name__ == "__main__":
    main()
