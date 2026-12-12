"""关系模型（一条关系 + 成员表 + 共用一本账）端到端验证。

跑法：./venv/bin/python test_bond_model.py
前提：后端在 127.0.0.1:8000 运行，SMS_DEV_MODE 下验证码固定 123456。
"""
import time

import requests

BASE = "http://127.0.0.1:8000/api"
CODE = "123456"

passed, failed = 0, 0


def check(name, cond, extra=""):
    global passed, failed
    if cond:
        passed += 1
        print(f"  PASS  {name}")
    else:
        failed += 1
        print(f"  FAIL  {name} {extra}")


def post(path, token=None, **kw):
    h = {"Authorization": f"Bearer {token}"} if token else {}
    return requests.post(f"{BASE}{path}", headers=h, timeout=15, **kw)


def get(path, token):
    return requests.get(f"{BASE}{path}", headers={"Authorization": f"Bearer {token}"}, timeout=15)


def register(nickname):
    phone = f"139{int(time.time() * 1000) % 100000000:08d}"
    r = post("/user/register", json={
        "phone": phone, "password": "123456", "nickname": nickname, "code": CODE,
    })
    assert r.status_code in (200, 201), f"注册失败 {r.status_code} {r.text}"
    body = r.json()
    return phone, body["access_token"], body.get("user", {}).get("id")


print("=" * 60)
print("关系模型：一条关系 + 成员表 + 共用一本账")
print("=" * 60)

phone_a, token_a, id_a = register("甲")
phone_b, token_b, id_b = register("乙")
print(f"账号：甲={id_a} 乙={id_b}")

# 1. 建立对等关系：一条记录，等对方确认
r = post("/bond", token_a, json={"bond_type": "couple", "subject_type": "user", "subject_id": id_b})
check("甲发起的伴侣关系创建成功", r.status_code == 200, r.text)
bond = r.json()
bond_id = bond["id"]
check("初始状态是 pending", bond.get("state") == "pending", bond)
check("kind=peer（对等）", bond.get("kind") == "peer", bond)

# 2. 乙能看到，并且标记为待自己确认
r = get("/bond/mine", token_b)
mine_b = [x for x in r.json() if x["bond"]["id"] == bond_id]
check("乙的关系列表里出现这条", len(mine_b) == 1, r.text)
if mine_b:
    check("awaiting_me=true", mine_b[0]["awaiting_me"] is True, mine_b[0])
    check("对等关系两端 role 都是 owner", mine_b[0]["role"] == "owner", mine_b[0])

# 3. 未确认前，乙不能在里面建约定（不是成员）
r = post(f"/bond/{bond_id}/commitment", token_b, json={"title": "先斩后奏", "rules_json": "{}"})
check("未确认前设置约定被拒", r.status_code in (403, 404), r.text)

# 4. 乙同意
r = post(f"/bond/{bond_id}/accept", token_b)
check("乙确认成功", r.status_code == 200, r.text)
check("状态转 active", r.json().get("state") == "active", r.text)

# 5. 一条关系，两份成员
r = get("/bond/mine", token_a)
mine_a = [x for x in r.json() if x["bond"]["id"] == bond_id]
check("甲只看到一条关系（不再有反向那条）", len(mine_a) == 1, r.text)
check("甲看到的是同一条 id", mine_a and mine_a[0]["bond"]["id"] == bond_id)

# 5.1 重复邀请 / 对方反向邀请，都不能再造一条
r = post("/bond", token_a, json={"bond_type": "couple", "subject_type": "user", "subject_id": id_b})
check("重复邀请返回同一条关系", r.status_code == 200 and r.json()["id"] == bond_id, r.text)
r = post("/bond", token_b, json={"bond_type": "couple", "subject_type": "user", "subject_id": id_a})
check("对方反向邀请也归到同一条", r.status_code == 200 and r.json()["id"] == bond_id, r.text)
r = post(f"/bond/{bond_id}/accept", token_b)
check("已生效的关系不能再确认一次", r.status_code == 404, r.text)

# 6. 约定：一方设定，另一方确认
r = post(f"/bond/{bond_id}/commitment", token_a, json={
    "title": "每天专注 60 分钟", "rules_json": "{}",
})
check("甲设定约定成功", r.status_code == 200, r.text)
cid = r.json()["id"]
r = post(f"/bond/commitment/{cid}/accept", token_a)
check("甲不能确认自己定的约定", r.status_code == 403, r.text)
r = post(f"/bond/commitment/{cid}/accept", token_b)
check("乙可以确认", r.status_code == 200, r.text)
check("确认后生效", r.json()["status"] == "active", r.text)

# 7. 共用一本账：两边看到同一个余额
r = post(f"/bond/{bond_id}/credit/grant", token_a, json={"minutes": 30, "description": "做到了一天"})
check("甲发币成功", r.status_code == 200, r.text)
check("记在关系账户上", r.json()["balance_after"] == 30, r.text)

bal_a = get(f"/bond/{bond_id}/credit", token_a).json()["balance"]
bal_b = get(f"/bond/{bond_id}/credit", token_b).json()["balance"]
check("甲看到 30", bal_a == 30, bal_a)
check("乙看到同一个 30（共用一本账）", bal_b == 30, bal_b)

r = post(f"/bond/{bond_id}/credit/grant", token_b, json={"minutes": 20, "description": "回你一个"})
check("乙也能发币（对等两端同权）", r.status_code == 200, r.text)
bal = get(f"/bond/{bond_id}/credit", token_a).json()["balance"]
check("累计到 50", bal == 50, bal)

# 8. 兑换：谁提的谁不能批
r = post(f"/bond/{bond_id}/redeem", token_b, json={
    "credit_amount": 20, "reward_type": "virtual", "reward_json": "{}",
})
check("乙申请兑换", r.status_code == 200, r.text)
rid = r.json()["id"]
r = post(f"/bond/redeem/{rid}/review", token_b, json={"approve": True})
check("乙不能批自己的申请", r.status_code == 403, r.text)
r = post(f"/bond/redeem/{rid}/review", token_a, json={"approve": True})
check("甲可以批", r.status_code == 200, r.text)
bal = get(f"/bond/{bond_id}/credit", token_b).json()["balance"]
check("批准后扣到 30", bal == 30, bal)

# 9. 结束关系：双方同时消失，币清零
r = requests.delete(f"{BASE}/bond/{bond_id}", headers={"Authorization": f"Bearer {token_b}"},
                    timeout=15)
check("任一端都能结束对等关系", r.status_code == 200, r.text)
ids_a = [x["bond"]["id"] for x in get("/bond/mine", token_a).json()]
ids_b = [x["bond"]["id"] for x in get("/bond/mine", token_b).json()]
check("甲列表里没有了", bond_id not in ids_a, ids_a)
check("乙列表里也没有了", bond_id not in ids_b, ids_b)

# 10. 家庭关系：成员是 guardian + ward，孩子档案不占成员行
r = post("/child", token_a, json={"name": "小明", "age": 8, "gender": "male"})
check("建孩子档案", r.status_code in (200, 201), r.text)
child_id = r.json().get("id")
r = post("/bond", token_a, json={"bond_type": "family", "subject_type": "child", "subject_id": child_id})
check("家庭关系建立", r.status_code == 200, r.text)
fam = r.json()
check("家庭关系是 active（家长授权即同意）", fam["state"] == "active", fam)
check("kind=guardian", fam["kind"] == "guardian", fam)
r = get(f"/bond/{fam['id']}/credit", token_a)
check("孩子关系的账户按关系建", r.status_code == 200, r.text)

print("-" * 60)
print(f"通过 {passed} 项，失败 {failed} 项")
raise SystemExit(1 if failed else 0)
