# -*- coding: utf-8 -*-
"""Fix garbled Chinese encouragement text in DB."""
from sqlalchemy import create_engine, text

URL = "mysql+pymysql://babygo:babygo123@127.0.0.1:3306/babygo_db?charset=utf8mb4"
GOOD = "今天也要做最棒的自己！"
FALLBACK = "你真棒，继续加油！"


def looks_broken(s: str) -> bool:
    if not s:
        return True
    if s.count("?") >= 3:
        return True
    if "\ufffd" in s:
        return True
    # only ascii punctuation / question marks
    if all(ord(c) < 128 for c in s) and any(c == "?" for c in s):
        return True
    return False


def main():
    eng = create_engine(URL)
    with eng.begin() as conn:
        rows = conn.execute(text("SELECT id, child_id, encouragement FROM child_habit_setting")).fetchall()
        print("before:")
        for r in rows:
            print(r.id, r.child_id, repr(r.encouragement))

        for r in rows:
            if looks_broken(r.encouragement or ""):
                conn.execute(
                    text("UPDATE child_habit_setting SET encouragement=:e WHERE id=:id"),
                    {"e": GOOD, "id": r.id},
                )

        conn.execute(
            text("UPDATE system_config SET value=:v WHERE `key`='kid_fallback_encouragement'"),
            {"v": FALLBACK},
        )
        exists = conn.execute(
            text("SELECT COUNT(*) FROM system_config WHERE `key`='kid_fallback_encouragement'")
        ).scalar()
        if not exists:
            conn.execute(
                text(
                    "INSERT INTO system_config (`key`, value, description) "
                    "VALUES ('kid_fallback_encouragement', :v, '默认鼓励语')"
                ),
                {"v": FALLBACK},
            )

        print("after:")
        for r in conn.execute(text("SELECT id, child_id, encouragement FROM child_habit_setting")).fetchall():
            print(r.id, r.child_id, repr(r.encouragement))


if __name__ == "__main__":
    main()
