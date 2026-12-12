# -*- coding: utf-8 -*-
import json
import urllib.request

req = urllib.request.Request(
    "http://127.0.0.1:8000/api/user/login",
    data=json.dumps({"phone": "13800138001", "password": "123456", "code": "123456"}).encode("utf-8"),
    headers={"Content-Type": "application/json"},
)
tok = json.load(urllib.request.urlopen(req))["access_token"]
req2 = urllib.request.Request(
    "http://127.0.0.1:8000/api/habit/child/22/today-plan",
    headers={"Authorization": "Bearer " + tok},
)
plan = json.load(urllib.request.urlopen(req2))
print("encouragement=", plan["habit"]["encouragement"])
print("child_name=", plan.get("child_name"))

# dump hex from db
from sqlalchemy import create_engine, text
eng = create_engine("mysql+pymysql://babygo:babygo123@127.0.0.1:3306/babygo_db?charset=utf8mb4")
with eng.begin() as conn:
    # force-fix remaining broken rows
    good = "今天也要做最棒的自己！"
    for r in conn.execute(text("SELECT id, encouragement, HEX(encouragement) hx FROM child_habit_setting")).fetchall():
        print("row", r.id, "hex=", r.hx, "text=", r.encouragement)
        s = r.encouragement or ""
        if "?" in s or "\ufffd" in s or not s:
            conn.execute(text("UPDATE child_habit_setting SET encouragement=:e WHERE id=:id"), {"e": good, "id": r.id})
    print("--- after force ---")
    for r in conn.execute(text("SELECT id, encouragement, HEX(encouragement) hx FROM child_habit_setting")).fetchall():
        print("row", r.id, "hex=", r.hx, "text=", r.encouragement)
