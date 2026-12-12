"""测试打卡奖励和积分系统修复"""
import requests
from jose import jwt

BASE = "http://localhost:8000/api"
JWT_SECRET = "babygo_jwt_secret_key_2026"


def main():
    # 1. 登录（账号不存在就先注册，避免写死手机号在别的库里失效）
    requests.post(f"{BASE}/user/register", json={
        "phone": "18988888888", "password": "123456", "nickname": "测试家长", "code": "123456"})
    r = requests.post(f"{BASE}/user/login", json={"phone": "18988888888", "password": "123456", "code": "123456"})
    assert r.status_code == 200, f"Login failed: {r.status_code}"
    token = r.json()["access_token"]
    payload = jwt.decode(token, JWT_SECRET, algorithms=["HS256"])
    print(f"[OK] Login success, role in JWT: {payload.get('role')}")
    headers = {"Authorization": f"Bearer {token}"}

    # 2. 获取打卡奖励配置
    r = requests.get(f"{BASE}/task/check/reward-config", headers=headers)
    assert r.status_code == 200, f"Get config failed: {r.status_code}"
    configs = r.json()
    print(f"[OK] Check reward configs: {len(configs)} items")
    for c in configs:
        print(f"     - {c['check_type']}: {c['reward_score']} stars")

    # 3. 获取儿童列表
    r = requests.get(f"{BASE}/child", headers=headers)
    children = r.json()
    child = children[0]
    child_id = child["id"]
    score_before = float(child["available_score"])
    print(f"[OK] Child {child_id} ({child['name']}), score before: {score_before}")

    # 4. 打卡
    r = requests.post(f"{BASE}/task/check", headers=headers, json={
        "child_id": child_id,
        "check_type": "homework",
        "content": "test homework check"
    })
    assert r.status_code == 200, f"Check failed: {r.status_code} {r.text}"
    record = r.json()
    score_change = float(record["score_change"])
    print(f"[OK] Check record created, score_change: {score_change}")
    assert score_change > 0, f"score_change should be > 0, got {score_change}"

    # 5. 验证积分增加
    r = requests.get(f"{BASE}/child", headers=headers)
    score_after = float(r.json()[0]["available_score"])
    print(f"[OK] Score after check: {score_after}")
    assert score_after == score_before + score_change, \
        f"Score mismatch: {score_before} + {score_change} != {score_after}"
    print(f"[OK] Score increased correctly: {score_before} -> {score_after}")

    # 6. 验证积分流水
    r = requests.get(f"{BASE}/reward/score/flow", headers=headers, params={"child_id": child_id})
    flows = r.json()
    latest_flow = flows[0]
    print(f"[OK] Latest score flow: before={latest_flow['balance_before']}, "
          f"after={latest_flow['balance_after']}, change={latest_flow['change_amount']}")
    assert float(latest_flow["balance_before"]) == score_before, \
        f"balance_before should be {score_before}, got {latest_flow['balance_before']}"
    assert float(latest_flow["balance_after"]) == score_after, \
        f"balance_after should be {score_after}, got {latest_flow['balance_after']}"

    # 7. 测试积分不能为负数 - 兑换超过余额的奖励
    r = requests.get(f"{BASE}/reward/config", headers=headers)
    rewards = r.json()
    if rewards:
        # 尝试多次兑换来耗尽积分
        reward = rewards[0]
        print(f"[OK] Testing negative score protection with reward: {reward['reward_name']} ({reward['required_score']} stars)")
        # 先获取当前积分
        r = requests.get(f"{BASE}/child", headers=headers)
        current_score = float(r.json()[0]["available_score"])
        # 尝试兑换一个高额奖励多次
        for i in range(10):
            r = requests.post(f"{BASE}/reward/exchange", headers=headers, json={
                "child_id": child_id,
                "reward_id": reward["id"]
            })
            if r.status_code == 400:
                print(f"[OK] Exchange blocked (insufficient score) after {i} exchanges")
                break
            # 审批通过以扣分
            exchange_id = r.json()["id"]
            requests.put(f"{BASE}/reward/exchange/{exchange_id}", headers=headers,
                         json={"status": 2, "remark": "approved"})
        # 验证积分不为负
        r = requests.get(f"{BASE}/child", headers=headers)
        final_score = float(r.json()[0]["available_score"])
        print(f"[OK] Final score: {final_score}")
        assert final_score >= 0, f"Score should not be negative, got {final_score}"
        print("[OK] Score is not negative")

    # 8. 测试管理员登录
    r = requests.post(f"{BASE}/user/login", json={"phone": "18900000000", "password": "123456", "code": "123456"})
    assert r.status_code == 200, f"Admin login failed: {r.status_code}"
    admin_token = r.json()["access_token"]
    admin_payload = jwt.decode(admin_token, JWT_SECRET, algorithms=["HS256"])
    admin_role = admin_payload.get("role")
    print(f"[OK] Admin login success, role: {admin_role}")
    assert admin_role == "admin", f"Admin role should be 'admin', got {admin_role}"

    print("\n========== All tests passed! ==========")


if __name__ == "__main__":
    main()
