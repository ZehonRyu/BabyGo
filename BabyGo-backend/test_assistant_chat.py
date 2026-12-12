"""小星对话：气泡里的聊天 + 目标草案 + AI 配置自检。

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
    phone = f"158{random.randint(10000000, 99999999)}"
    r = requests.post(f"{B}/user/register", json={
        "phone": phone, "password": "123456", "code": "123456", "nickname": tag,
    })
    assert r.status_code in (200, 201), r.text
    data = r.json()
    return {"Authorization": f"Bearer {data['access_token']}"}, data.get("user_id") or data["user"]["id"]


def chat(H, msgs, **kw):
    return requests.post(f"{B}/assistant/chat", headers=H,
                         json={"messages": msgs, **kw}, timeout=60)


print("=" * 60)
print("小星对话")
print("=" * 60)

H, uid = reg("对话")

# 1. 自检：模型到底通不通
r = requests.get(f"{B}/assistant/ping", headers=H, timeout=40)
check("自检有返回", r.status_code == 200, r.text[:200])
ping = r.json()
check("自检说清了模型名", bool(ping.get("model")), ping)
print("   模型：", ping.get("model"), "可达：", ping.get("ok"), ping.get("error", ""))

# 2. 一句吐槽：应该是聊天，不能硬塞草案
r = chat(H, [{"role": "user", "text": "今天上班被气到了，啥都不想说"}])
d = r.json()
check("吐槽得到回应", r.status_code == 200 and d.get("say"), r.text[:200])
check("吐槽不硬塞草案", d.get("draft") is None, d)

# 3. 明确说想改的事 + 给足条件 → 出草案，但不写库
msgs = [{"role": "user", "text": "晚上一刷手机就停不下来"}]
r1 = chat(H, msgs).json()
check("第一轮有回应", bool(r1.get("say")), r1)
msgs += [{"role": "assistant", "text": r1.get("say", "")},
         {"role": "user", "text": "睡前半小时，就在沙发上翻书"}]
r2 = chat(H, msgs).json()
draft = r2.get("draft")
check("第二轮给出草案", isinstance(draft, dict), r2)
if isinstance(draft, dict):
    check("草案标题不空", bool(draft.get("title")), draft)
    # 模型可能自作主张改成「十分钟」——那也算听懂并压小了，
    # 关键是量词必须是分钟，不能退化成「1 次」这种没法验证的东西
    check("时长被认成分钟",
          draft.get("unit") == "分钟" and draft.get("daily_target") > 0, draft)
    check("时长类目标按专注记", draft.get("kind") == "focus", draft)
    check("有今天能做的第一步", bool(draft.get("first_step")), draft)

before = requests.get(f"{B}/goal/list", headers=H).json()["items"]
check("草案不写库", before == [], before)

# 4. 带着草案改：不能从头再问一遍
r3 = chat(H, msgs + [{"role": "assistant", "text": "先这样"}],
          current=draft).json()
check("带草案来会给新草案", isinstance(r3.get("draft"), dict), r3)
if isinstance(r3.get("draft"), dict):
    check("改完还是个能用草案", bool(r3["draft"].get("title")), r3["draft"])

# 5. 上限 3 个：第四个只提醒，不再给草案
for i in range(3):
    requests.post(f"{B}/goal/commit", headers=H, json={
        "title": f"测试目标{i}", "kind": "check", "daily_target": 1,
        "unit": "次", "period_days": 7, "reward_score": 0,
        "first_step": "今天做一次",
    })
r4 = chat(H, [{"role": "user", "text": "再给我加一个每天跑 5 公里的目标"}]).json()
check("到上限不再给草案", r4.get("draft") is None, r4)
check("到上限会解释", "三个" in (r4.get("say") or "") or "上限" in (r4.get("say") or ""), r4.get("say"))

# 6. 首页今日目标
r = requests.get(f"{B}/goal/today", headers=H)
t = r.json()
check("今日目标可读", r.status_code == 200, r.text[:200])
check("今日目标最多 3 条", len(t.get("items", [])) <= 3, t)
check("今日目标带完成数", "done_today" in t, t)

# 7. 孩子会话不能替家长定目标
r = requests.post(f"{B}/child", headers=H, json={
    "name": "小明", "age": 9, "gender": "male", "avatar": "",
})
kid = r.json() if r.status_code in (200, 201) else {}
kid_id = kid.get("id")
check("建了孩子档案", bool(kid_id), r.text[:200])
if kid_id:
    r = requests.post(f"{B}/user/enter-kid-session", headers=H, json={"child_id": kid_id})
    ok_kid = r.status_code == 200
    check("能进孩子会话", ok_kid, r.text[:200])
    if ok_kid:
        kh = {"Authorization": f"Bearer {r.json()['access_token']}"}
        rk = requests.post(f"{B}/assistant/chat", headers=kh,
                           json={"messages": [{"role": "user", "text": "帮我定个每天读两页书"}],
                                 "subject_type": "user", "subject_id": uid},
                           timeout=60)
        check("孩子会话能聊", rk.status_code == 200, rk.text[:200])
        kd = rk.json().get("draft")
        if kd:
            check("孩子定的目标是给孩子自己的", kd.get("subject_type") == "child", kd)
            check("给孩子的目标要点头", kd.get("need_confirm") is True, kd)

print("=" * 60)
print(f"通过 {OK} / 失败 {FAIL}")
print("=" * 60)
