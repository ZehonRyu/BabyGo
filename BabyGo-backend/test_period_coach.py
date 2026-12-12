"""第 3~8 批（按期结算、记录册、设备码、教练）的端到端验证。

跑法：./venv/bin/python test_period_coach.py
"""
import time
import requests

B = "http://127.0.0.1:8000/api"
OK = FAIL = 0


def check(name, cond, extra=""):
    global OK, FAIL
    if cond:
        OK += 1
        print(f"PASS {name}")
    else:
        FAIL += 1
        print(f"FAIL {name} {str(extra)[:220]}")


def phone():
    return f"137{int(time.time() * 1000) % 100000000:08d}"


def reg(nick):
    p = phone()
    r = requests.post(f"{B}/user/register", json={
        "phone": p, "password": "123456", "nickname": nick, "code": "123456"})
    assert r.status_code in (200, 201), r.text
    t = r.json()["access_token"]
    return p, {"Authorization": f"Bearer {t}"}


def new_token(p):
    r = requests.post(f"{B}/user/login", json={"phone": p, "password": "123456", "code": "123456"})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


# ---------- 家庭：约定按期结算 + 记录册 + 设备码 ----------
p1, H1 = reg("爸爸")
c = requests.post(f"{B}/child", headers=H1, json={"name": "小雨", "age": 8, "gender": "female"})
check("建档", c.status_code in (200, 201), c.text)
cid = c.json()["id"]
bd = requests.post(f"{B}/bond", headers=H1, json={
    "bond_type": "family", "subject_type": "child", "subject_id": cid})
check("家庭关系建立", bd.status_code in (200, 201), bd.text)
bid = bd.json()["id"]

cm = requests.post(f"{B}/bond/{bid}/commitment", headers=H1, json={
    "title": "每天读书 20 分钟", "period_days": 7, "share_location": True})
check("设约定带周期", cm.status_code in (200, 201) and cm.json().get("period_days") == 7, cm.text)
cmid = cm.json()["id"]
check("初始为待确认", cm.json()["status"] == "pending", cm.text)

# 孩子设备码 → 激活 → 拿到 kid 会话
dc = requests.post(f"{B}/bond/{bid}/device-code", headers=H1)
check("生成设备码", dc.status_code == 200 and len(dc.json().get("code", "")) == 6, dc.text)
code = dc.json()["code"]

act = requests.post(f"{B}/user/activate-device", json={"code": code, "device_id": "kid-phone-1"})
check("设备码激活", act.status_code == 200, act.text)
KH = {"Authorization": f"Bearer {act.json()['access_token']}"}
check("激活的是 kid 会话", act.json().get("session_role") == "kid", act.text)
check("激活带 child_id", act.json().get("session_child_id") == cid, act.text)

again = requests.post(f"{B}/user/activate-device", json={"code": code})
check("设备码只能用一次", again.status_code == 400, again.text)

bad = requests.post(f"{B}/user/activate-device", json={"code": "ZZZZZZ"})
check("错码被拒", bad.status_code == 400, bad.text)

# 家长那台手机没被踢下线
me = requests.get(f"{B}/user/me", headers=H1)
check("家长会话仍有效", me.status_code == 200, me.text)

# 孩子确认约定（期从确认起算）
ac = requests.post(f"{B}/bond/commitment/{cmid}/accept", headers=KH)
check("孩子确认约定", ac.status_code == 200 and ac.json()["status"] == "active", ac.text)
accepted = ac.json()
check("确认后期开始计时", accepted.get("period_start") and accepted.get("period_end"), ac.text)

# 孩子上报履约：今天一条
ev = requests.post(f"{B}/bond/{bid}/event", headers=KH, json={
    "event_type": "fulfill", "commitment_id": cmid})
check("孩子上报履约", ev.status_code in (200, 201), ev.text)
check("事件按 child 记录", ev.json().get("actor_type") == f"child:{cid}", ev.text)

# 设备心跳
hb = requests.post(f"{B}/bond/{bid}/device/heartbeat", headers=KH, json={
    "lat": 39.9042, "lng": 116.4074, "text": "北京市东城区"})
check("设备心跳", hb.status_code == 200, hb.text)

dev = requests.get(f"{B}/bond/{bid}/device", headers=H1)
check("家长看到设备状态", dev.status_code == 200 and dev.json().get("has_device"), dev.text)
check("设备状态带最后位置", (dev.json().get("last_location") or {}).get("text") == "北京市东城区", dev.text)
check("设备状态给的是小时数而非结论", "hours_offline" in dev.json(), dev.text)

# 提前结算
st = requests.post(f"{B}/bond/commitment/{cmid}/settle", headers=H1)
check("提前结算", st.status_code == 200 and st.json()["status"] == "settled", st.text)
st2 = requests.post(f"{B}/bond/commitment/{cmid}/settle", headers=H1)
check("重复结算被拒", st2.status_code == 400, st2.text)

jr = requests.get(f"{B}/bond/{bid}/journal", headers=H1)
check("结算生成册子页", jr.status_code == 200 and len(jr.json()) == 1, jr.text)
page = jr.json()[0]
check("册子记录达成天数", page["ward_days"] == 1, page)
check("册子记录总天数", page["total_days"] >= 1, page)
check("册子给了结算币", page["credit_minutes"] == 10, page)

note = requests.post(f"{B}/bond/journal/{page['id']}/note", headers=H1, json={"note": "第一周还行"})
check("册子补一句话", note.status_code == 200 and note.json()["note"] == "第一周还行", note.text)

# 续一期
rn = requests.post(f"{B}/bond/commitment/{cmid}/renew", headers=H1, json={"period_days": 7})
check("续一期", rn.status_code == 200 and rn.json()["round_no"] == 2, rn.text)
check("新一期重新待确认", rn.json()["status"] == "pending", rn.text)

# ---------- 对等：双方都达标才发共同奖励 ----------
pa, HA = reg("甲")
pb, HB = reg("乙")
bd2 = requests.post(f"{B}/bond", headers=HA, json={
    "bond_type": "couple", "subject_type": "user", "subject_id": int(
        requests.get(f"{B}/user/me", headers=HB).json()["id"])})
check("对等关系待确认", bd2.status_code in (200, 201) and bd2.json()["state"] == "pending", bd2.text)
bid2 = bd2.json()["id"]
ac2 = requests.post(f"{B}/bond/{bid2}/accept", headers=HB)
check("对方确认生效", ac2.status_code == 200 and ac2.json()["state"] == "active", ac2.text)

cm2 = requests.post(f"{B}/bond/{bid2}/commitment", headers=HA, json={
    "title": "每天一起读书", "period_days": 1, "share_location": True})
cmid2 = cm2.json()["id"]
ac3 = requests.post(f"{B}/bond/commitment/{cmid2}/accept", headers=HB)
check("对等确认约定", ac3.status_code == 200, ac3.text)

# 位置共享是约定项：双方各报各的坐标，看到的都是对方的
hb_a = requests.post(f"{B}/bond/{bid2}/device/heartbeat", headers=HA, json={
    "lat": 31.23, "lng": 121.47, "text": "甲在上海"})
check("甲上报坐标", hb_a.status_code == 200 and hb_a.json().get("location_shared"), hb_a.text)
hb_b = requests.post(f"{B}/bond/{bid2}/device/heartbeat", headers=HB, json={
    "lat": 39.90, "lng": 116.40, "text": "乙在北京"})
check("乙上报坐标", hb_b.status_code == 200 and hb_b.json().get("location_shared"), hb_b.text)
da = requests.get(f"{B}/bond/{bid2}/device", headers=HA)
db = requests.get(f"{B}/bond/{bid2}/device", headers=HB)
check("甲看到乙的坐标", (da.json().get("last_location") or {}).get("text") == "乙在北京", da.text)
check("乙看到甲的坐标", (db.json().get("last_location") or {}).get("text") == "甲在上海", db.text)

# 甲做了、乙没做
requests.post(f"{B}/bond/{bid2}/event", headers=HA, json={"event_type": "fulfill", "commitment_id": cmid2})
st3 = requests.post(f"{B}/bond/commitment/{cmid2}/settle", headers=HA)
check("对等提前结算", st3.status_code == 200, st3.text)
jr2 = requests.get(f"{B}/bond/{bid2}/journal", headers=HA).json()
check("一方没做：不通过", jr2 and jr2[0]["passed"] is False, jr2)
check("一方没做：无共同奖励", jr2 and jr2[0]["credit_minutes"] == 10, jr2)

acc = requests.get(f"{B}/bond/{bid2}/credit", headers=HA)
check("个人部分照发（做一天给一天）", acc.json()["balance"] == 10, acc.text)

# 结算后共享自动关闭：坐标清空、不再展示，但心跳状态还在
after = requests.get(f"{B}/bond/{bid2}/device", headers=HA)
check("结算后共享关闭", after.json().get("share_location") is False, after.text)
check("结算后坐标抹掉", after.json().get("last_location") is None, after.text)
check("结算后仍看得到设备在线状态", after.json().get("has_device") is True, after.text)

# ---------- 教练 ----------
pr = requests.get(f"{B}/coach/profile", headers=HA)
check("教练档案", pr.status_code == 200, pr.text)
check("教练默认见习", pr.json()["level"] == 1, pr.text)

pl = requests.post(f"{B}/coach/plan", headers=HA, json={"title": "写 300 字"})
check("教练安排一件事", pl.status_code == 200, pl.text)
pid = pl.json()["id"]
dn = requests.post(f"{B}/coach/plan/{pid}/done", headers=HA)
check("打勾", dn.status_code == 200 and dn.json()["done"] is True, dn.text)

pr2 = requests.get(f"{B}/coach/profile", headers=HA).json()
check("完成一件折算额度", pr2["quota"]["earned_minutes"] >= 25, pr2)
check("连续天数 +1", pr2["streak_days"] >= 1, pr2)

rd = requests.post(f"{B}/coach/redeem", headers=HA, json={"minutes": 20, "reward": "刷 20 分钟视频"})
check("申请兑换进入冷静期", rd.status_code == 200 and rd.json()["status"] == "cooling", rd.text)
rid = rd.json()["id"]
cf = requests.post(f"{B}/coach/redeem/{rid}/confirm", headers=HA)
check("冷静期内不能确认", cf.status_code == 400, cf.text)
cc = requests.delete(f"{B}/coach/redeem/{rid}", headers=HA)
check("冷静期内可撤销", cc.status_code == 200, cc.text)
over = requests.post(f"{B}/coach/redeem", headers=HA, json={"minutes": 240})
check("超额申请被拒", over.status_code == 400, over.text)

ch = requests.post(f"{B}/coach/chat", headers=HA, json={"message": "今天不想动"})
check("教练能回话", ch.status_code == 200 and len(ch.json().get("reply", "")) > 4, ch.text)

print(f"\n== 通过 {OK} 项，失败 {FAIL} 项 ==")
raise SystemExit(1 if FAIL else 0)
