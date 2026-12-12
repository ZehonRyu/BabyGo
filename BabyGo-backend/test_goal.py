"""目标这一层：对话出草案 → 确认才落库 → 进度回读。

跑之前先起后端：./scripts/start-backend.sh restart
"""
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
    r = requests.post(f"{B}/user/register", json={
        "phone": phone, "password": "123456", "code": "123456", "nickname": tag,
    })
    assert r.status_code in (200, 201), r.text
    data = r.json()
    token = data["access_token"]
    return {"Authorization": f"Bearer {token}"}, data.get("user_id") or data["user"]["id"]


print("=" * 60)
print("目标：对话 → 草案 → 确认 → 进度")
print("=" * 60)

H, uid = reg("目标")

# 1. 说一句话拿草案，草案不落库
r = requests.post(f"{B}/goal/draft", headers=H,
                  json={"text": "我想每天读点书，别定太大", "round": 1})
check("草案接口可用", r.status_code == 200, r.text)
d = r.json()
check("返回草案或追问", d.get("mode") in ("draft", "question"), r.text)
if d.get("mode") == "draft":
    draft = d["draft"]
    check("草案有标题", bool(draft.get("title")), r.text)
    check("草案有今天那件事", bool(draft.get("first_step")), r.text)
    check("草案不超上限", 1 <= draft.get("period_days", 0) <= 90, r.text)
else:
    draft = {
        "title": "每天读2页书", "why": "想让书变成每天都会碰一下的东西",
        "kind": "check", "daily_target": 2, "unit": "页",
        "times_per_week": 7, "period_days": 7, "reward_score": 5,
        "first_step": "睡前读 2 页",
    }

r = requests.get(f"{B}/goal/list", headers=H)
check("草案没有偷偷写库", r.status_code == 200 and r.json()["items"] == [], r.text)

# 2. 确认才落库；自己设的目标自己点完就生效
payload = dict(draft, subject_type="user", subject_id=uid)
r = requests.post(f"{B}/goal/commit", headers=H, json=payload)
check("提交成功", r.status_code == 200, r.text)
g1 = r.json()
check("自己的目标直接生效", g1.get("status") == "active", r.text)
check("挂了今天那件事", bool(g1.get("task_id")), r.text)
check("周期天数对得上", g1.get("days_left") == 7, str(g1.get("days_left")))

r = requests.get(f"{B}/goal/list", headers=H)
check("列表能看到", len(r.json()["items"]) == 1, r.text)
check("每天 7 次说成每天", r.json()["items"][0]["standard"].startswith("每天"), r.text)

# 3. 进度：先空，再打卡
r = requests.post(f"{B}/goal/{g1['id']}/review", headers=H)
check("进度可读", r.status_code == 200, r.text)
check("一开始今天没做", r.json()["done_today"] is False, r.text)

r = requests.post(f"{B}/task/check", headers=H,
                  json={"task_id": g1["task_id"], "check_type": "homework", "content": "读了 2 页"})
check("打卡能落到目标的任务上", r.status_code == 200, r.text)
r = requests.post(f"{B}/goal/{g1['id']}/review", headers=H)
check("打卡后今天算做到", r.json()["done_today"] is True, r.text)
check("这周计数跟着走", r.json()["week_done"] == 1, r.text)
check("有话说", bool(r.json().get("advice")), r.text)

# 4. 上限 3：AI 会热情地给你设八个，必须有人拦
for i in range(2):
    requests.post(f"{B}/goal/commit", headers=H, json=dict(payload, title=f"第{i+2}个目标"))
r = requests.get(f"{B}/goal/list", headers=H)
check("最多 3 个进行中", len([g for g in r.json()["items"] if g["status"] in ("active", "pending")]) == 3, r.text)
r = requests.post(f"{B}/goal/commit", headers=H, json=dict(payload, title="第四个"))
check("第四个被拒", r.status_code == 400, r.text)

# 5. 给孩子设目标：先挂起，家长点不算，孩子自己点才算
r = requests.post(f"{B}/child", headers=H, json={"name": "小测", "age": 8})
check("建孩子档案", r.status_code == 200, r.text)
cid = r.json()["id"]

r = requests.post(f"{B}/goal/commit", headers=H,
                  json=dict(payload, subject_type="child", subject_id=cid, title="每天读 10 页"))
check("给孩子的目标先挂起", r.status_code == 200 and r.json()["status"] == "pending", r.text)
child_goal = r.json()["id"]

r = requests.post(f"{B}/goal/{child_goal}/confirm", headers=H)
check("家长替孩子点不算", r.status_code == 403, r.text)

r = requests.post(f"{B}/user/enter-kid-session", headers=H, json={"child_id": cid})
check("能进孩子会话", r.status_code == 200, r.text)
KH = {"Authorization": f"Bearer {r.json()['access_token']}"}
r = requests.post(f"{B}/goal/{child_goal}/confirm", headers=KH)
check("孩子点头才生效", r.status_code == 200 and r.json()["status"] == "active", r.text)

r = requests.get(f"{B}/goal/list", headers=KH, params={"subject_type": "child", "subject_id": cid})
check("孩子能看到自己的目标", len(r.json()["items"]) == 1, r.text)
check("主体名字是孩子", r.json()["subject_name"] == "小测", r.text)

print("=" * 60)
print(f"通过 {OK} / 失败 {FAIL}")
print("=" * 60)
raise SystemExit(1 if FAIL else 0)
