"""通用主体 + DIY 教练端到端验证。"""
import random
import requests

B = "http://127.0.0.1:8000/api"
OK = FAIL = 0


def check(name, cond, extra=""):
    global OK, FAIL
    if cond:
        OK += 1
        print("PASS ", name)
    else:
        FAIL += 1
        print("FAIL ", name, extra)


def reg(tag):
    phone = f"159{random.randint(10000000, 99999999)}"
    r2 = requests.post(f"{B}/user/register", json={
        "phone": phone, "password": "123456", "code": "123456", "nickname": tag,
    })
    assert r2.status_code in (200, 201), r2.text
    token = r2.json()["access_token"]
    uid = r2.json().get("user_id") or r2.json().get("user", {}).get("id")
    return phone, {"Authorization": f"Bearer {token}"}, uid


print("=" * 60)
print("通用主体 + DIY 教练")
print("=" * 60)

phone, H, uid = reg("自己")
check("注册拿到用户 id", bool(uid), str(uid))

# 1. 自己打卡：不传 child_id 也能打
r = requests.post(f"{B}/task/check", headers=H, json={
    "check_type": "homework", "content": "自己读书 20 分钟",
})
check("自己打卡不需要孩子档案", r.status_code == 200, r.text)
check("打卡主体认成自己", r.json().get("subject_type") == "user", r.text)
check("自己打卡不发家长星星", r.json().get("score_change") == 0, r.text)

# 2. 自己的打卡统计
r = requests.get(f"{B}/task/check/today-stats", headers=H)
check("自己的今日统计可用", r.status_code == 200 and r.json().get("today_count") == 1, r.text)
r = requests.get(f"{B}/task/check/week-stats", headers=H)
check("自己的周趋势可用", r.status_code == 200, r.text)
r = requests.get(f"{B}/task/check/list", headers=H)
check("自己的打卡列表可用", len(r.json()) == 1, r.text)

# 3. 自己的番茄专注
r = requests.post(f"{B}/tomato", headers=H, json={
    "plan_duration_minutes": 25, "device_type": "android",
})
check("自己能开番茄专注", r.status_code == 200, r.text)
check("番茄主体认成自己", r.json().get("subject_type") == "user", r.text)
tid = r.json().get("id")
r = requests.get(f"{B}/tomato/status", headers=H)
check("自己的专注状态可读", r.status_code == 200 and r.json().get("active") is True, r.text)
r = requests.put(f"{B}/tomato/{tid}/stop", headers=H, json={"status": 2})
check("自己能结束专注", r.status_code == 200, r.text)

# 4. 多教练 DIY
r = requests.get(f"{B}/coach/personas", headers=H)
check("默认有一个教练", r.status_code == 200 and len(r.json()) >= 1, r.text)
default_pid = r.json()[0]["id"]

r = requests.post(f"{B}/coach/personas", headers=H, json={
    "name": "读书教练", "style": "strict", "focus": "每天读书",
    "nudge_push": True, "nudge_voice": True,
})
check("能 DIY 第二个教练", r.status_code == 200, r.text)
pid = r.json().get("id")
check("教练风格保存", r.json().get("style") == "strict", r.text)
check("督促开关保存", r.json().get("nudge", {}).get("voice") is True, r.text)

r = requests.get(f"{B}/coach/personas", headers=H)
check("现在有两个教练", len(r.json()) == 2, r.text)

# 5. 和指定教练对话定目标
r = requests.post(f"{B}/coach/personas/{pid}/goals", headers=H, json={
    "title": "每天读书 20 分钟", "criteria": "睡前读完一章",
})
check("教练能定目标", r.status_code == 200, r.text)
gid = r.json().get("id")
r = requests.get(f"{B}/coach/personas/{pid}/goals", headers=H)
check("目标列表可读", len(r.json()) == 1, r.text)

r = requests.post(f"{B}/coach/chat", headers=H, json={
    "message": "我想每天读书", "persona_id": pid,
})
check("能跟指定教练说话", r.status_code == 200, r.text)
check("回复里带这位教练", r.json().get("profile", {}).get("persona", {}).get("id") == pid, r.text)

# 6. 督促面板
r = requests.get(f"{B}/coach/personas/{pid}/nudge", headers=H)
check("督促面板可读", r.status_code == 200, r.text)
check("没安排时提示需要督促", r.json().get("needs_nudge") is True, r.text)

r = requests.post(f"{B}/coach/personas/{pid}/plan", headers=H, json={"title": "今晚读一章"})
check("教练能安排今天的事", r.status_code == 200, r.text)
plan_id = r.json().get("id")
r = requests.post(f"{B}/coach/plan/{plan_id}/done", headers=H)
check("能标记完成", r.status_code == 200, r.text)
r = requests.get(f"{B}/coach/personas/{pid}/nudge", headers=H)
check("完成后今天不用催", r.json().get("today", {}).get("done") == 1, r.text)

# 7. 搭档视角：没有关系的账号不能看别人的主体记录
phone2, H2, uid2 = reg("路人")
r = requests.get(f"{B}/task/check/list", headers=H2, params={"subject_type": "user", "subject_id": uid})
check("没有关系的人不能看搭档记录", r.status_code == 404, r.text)

print("=" * 60)
print(f"== 通过 {OK} 项，失败 {FAIL} 项 ==")
