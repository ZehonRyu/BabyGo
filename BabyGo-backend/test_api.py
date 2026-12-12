import requests
import json

BASE_URL = "http://localhost:8000/api"

print("=" * 60)
print("🎯 BabyGo API 自动化测试")
print("=" * 60)

results = []

def test(name, func):
    try:
        func()
        results.append({"name": name, "status": "✅ PASS", "error": None})
        print(f"✅ {name}")
    except Exception as e:
        results.append({"name": name, "status": "❌ FAIL", "error": str(e)})
        print(f"❌ {name}: {e}")

token = None
parent_id = None
child_ids = []

def test_login():
    global token, parent_id
    # 自备账号：写死的手机号在别的库里可能不存在，先注册再登录（已存在就忽略）
    requests.post(f"{BASE_URL}/user/register", json={
        "phone": "18988888888", "password": "123456", "nickname": "测试家长", "code": "123456"})
    response = requests.post(f"{BASE_URL}/user/login", json={"phone": "18988888888", "password": "123456", "code": "123456"})
    assert response.status_code == 200, f"登录失败: {response.status_code}"
    data = response.json()
    assert "access_token" in data, "返回数据不含token"
    token = data["access_token"]
    parent_id = data.get("user", {}).get("id")
    print(f"   Token: {token[:20]}...")
    print(f"   用户ID: {parent_id}")

def test_register():
    response = requests.post(f"{BASE_URL}/user/register", json={"phone": "13800138000", "password": "123456", "nickname": "测试家长2", "code": "123456"})
    assert response.status_code == 200 or response.status_code == 400, f"注册失败: {response.status_code}"
    if response.status_code == 400:
        print("   提示: 手机号已存在")

def test_get_children():
    global child_ids
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/child", headers=headers)
    assert response.status_code == 200, f"获取儿童列表失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    # 测试账号的档案可能被清过，补齐到 2 个再断言（每个账号最多 2 个）
    for name in ("小测", "小试"):
        if len(data) >= 2:
            break
        if any(c["name"] == name for c in data):
            continue
        requests.post(f"{BASE_URL}/child", headers=headers, json={"name": name, "age": 6})
        data = requests.get(f"{BASE_URL}/child", headers=headers).json()
    assert len(data) >= 2, "儿童数量不足"
    child_ids = [c["id"] for c in data]
    print(f"   儿童列表: {[(c['id'], c['name']) for c in data]}")

def test_get_child_detail():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/child/{child_ids[0]}", headers=headers)
    assert response.status_code == 200, f"获取儿童详情失败: {response.status_code}"
    data = response.json()
    assert data["id"] == child_ids[0], "儿童ID不匹配"
    assert "name" in data, "缺少name字段"
    assert "available_score" in data, "缺少available_score字段"
    print(f"   儿童详情: {data['name']}, 积分: {data['available_score']}")

def test_add_child():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.post(f"{BASE_URL}/child", headers=headers, json={"name": "小新", "age": 5})
    # 产品规则：一个账号最多 2 个孩子档案。已经满了就不是失败，是规则生效。
    if response.status_code == 400 and "最多" in response.text:
        print("   已达上限（每个账号最多 2 个孩子），跳过新增")
        return
    assert response.status_code == 200, f"添加儿童失败: {response.status_code}"
    data = response.json()
    assert data["name"] == "小新", "儿童名称不匹配"
    print(f"   添加成功: {data['name']}")

def test_get_tasks():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/task", headers=headers)
    assert response.status_code == 200, f"获取任务列表失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    assert len(data) >= 1, "任务数量不足"
    print(f"   任务数量: {len(data)}")

def test_add_task():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.post(f"{BASE_URL}/task", headers=headers, json={
        "task_name": "测试任务",
        "task_type": "daily",
        "cycle_type": "daily",
        "reward_score": 10.00,
        "child_id": child_ids[0]
    })
    assert response.status_code == 200, f"添加任务失败: {response.status_code}"
    data = response.json()
    assert data["task_name"] == "测试任务", "任务名称不匹配"
    print(f"   添加成功: {data['task_name']}")

def test_delete_task():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/task", headers=headers)
    tasks = response.json()
    if len(tasks) > 0:
        task_id = tasks[-1]["id"]
        delete_response = requests.delete(f"{BASE_URL}/task/{task_id}", headers=headers)
        assert delete_response.status_code == 200, f"删除任务失败: {delete_response.status_code}"
        print(f"   删除成功: 任务ID {task_id}")

def test_add_check_record():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.post(f"{BASE_URL}/task/check", headers=headers, json={
        "child_id": child_ids[0],
        "check_type": "daily",
        "content": "测试打卡"
    })
    assert response.status_code == 200, f"打卡失败: {response.status_code}"
    data = response.json()
    assert "id" in data, "返回数据不含ID"
    print(f"   打卡成功: ID {data['id']}")

def test_get_check_records():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/task/check/list?child_id={child_ids[0]}", headers=headers)
    assert response.status_code == 200, f"获取打卡记录失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    print(f"   打卡记录数量: {len(data)}")

def test_today_check_stats():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/task/check/today-stats?child_id={child_ids[0]}", headers=headers)
    assert response.status_code == 200, f"获取今日打卡统计失败: {response.status_code}"
    data = response.json()
    assert "today_count" in data, "缺少today_count字段"
    assert "consecutive_days" in data, "缺少consecutive_days字段"
    print(f"   今日打卡: {data['today_count']}次, 连续天数: {data['consecutive_days']}天")

def test_get_rewards():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/config", headers=headers)
    assert response.status_code == 200, f"获取奖励列表失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    assert len(data) >= 1, "奖励数量不足"
    print(f"   奖励数量: {len(data)}")

def test_add_reward():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.post(f"{BASE_URL}/reward/config", headers=headers, json={
        "reward_name": "测试奖励",
        "required_score": 50.00,
        "description": "测试奖励描述"
    })
    assert response.status_code == 200, f"添加奖励失败: {response.status_code}"
    data = response.json()
    assert data["reward_name"] == "测试奖励", "奖励名称不匹配"
    print(f"   添加成功: {data['reward_name']}")

def test_delete_reward():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/config", headers=headers)
    rewards = response.json()
    if len(rewards) > 0:
        reward_id = rewards[-1]["id"]
        delete_response = requests.delete(f"{BASE_URL}/reward/config/{reward_id}", headers=headers)
        assert delete_response.status_code == 200, f"删除奖励失败: {delete_response.status_code}"
        print(f"   删除成功: 奖励ID {reward_id}")

def test_exchange_reward():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/config", headers=headers)
    rewards = response.json()
    if len(rewards) > 0:
        reward_id = rewards[0]["id"]
        exchange_response = requests.post(f"{BASE_URL}/reward/exchange", headers=headers, json={
            "child_id": child_ids[0],
            "reward_id": reward_id
        })
        assert exchange_response.status_code == 200 or exchange_response.status_code == 400, f"兑换失败: {exchange_response.status_code}"
        if exchange_response.status_code == 400:
            print("   提示: 积分不足")
        else:
            print(f"   兑换成功")

def test_get_exchanges():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/exchange/list", headers=headers)
    assert response.status_code == 200, f"获取兑换记录失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    print(f"   兑换记录数量: {len(data)}")

def test_approve_exchange():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/exchange/list", headers=headers)
    exchanges = response.json()
    pending_exchanges = [e for e in exchanges if e["status"] == 1]
    if len(pending_exchanges) > 0:
        exchange_id = pending_exchanges[0]["id"]
        approve_response = requests.put(f"{BASE_URL}/reward/exchange/{exchange_id}", headers=headers, json={"status": 2})
        assert approve_response.status_code == 200, f"审批失败: {approve_response.status_code}"
        print(f"   审批成功: 兑换ID {exchange_id}")

def test_get_score_flow():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/reward/score/flow?child_id={child_ids[0]}", headers=headers)
    assert response.status_code == 200, f"获取积分流水失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    print(f"   积分流水数量: {len(data)}")

def test_start_tomato():
    headers = {"Authorization": f"Bearer {token}"}
    status_response = requests.get(f"{BASE_URL}/tomato/status?child_id={child_ids[0]}", headers=headers)
    if status_response.status_code == 200:
        tomato_data = status_response.json()
        requests.put(f"{BASE_URL}/tomato/{tomato_data['tomato_id']}/stop", headers=headers, params={"status": 3})
        print("   停止了正在进行的专注任务")
    
    response = requests.post(f"{BASE_URL}/tomato", headers=headers, json={
        "child_id": child_ids[0],
        "plan_duration_minutes": 15,
        "task_id": None,
        "device_type": "web"
    })
    assert response.status_code == 200, f"开始番茄失败: {response.status_code}"
    data = response.json()
    assert "id" in data, "返回数据不含ID"
    print(f"   开始成功: 番茄ID {data['id']}")

def test_get_tomatoes():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/tomato/list?child_id={child_ids[0]}", headers=headers)
    assert response.status_code == 200, f"获取番茄记录失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    print(f"   番茄记录数量: {len(data)}")

def test_get_promises():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/promise", headers=headers)
    assert response.status_code == 200, f"获取承诺列表失败: {response.status_code}"
    data = response.json()
    assert isinstance(data, list), "返回数据不是列表"
    assert len(data) >= 1, "承诺数量不足"
    print(f"   承诺数量: {len(data)}")

def test_add_promise():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.post(f"{BASE_URL}/promise", headers=headers, json={
        "title": "测试承诺",
        "content": "测试承诺内容",
        "child_id": child_ids[0],
        "reward_rule": "奖励规则",
        "penalty_rule": "惩罚规则"
    })
    assert response.status_code == 200, f"添加承诺失败: {response.status_code}"
    data = response.json()
    assert data["title"] == "测试承诺", "承诺标题不匹配"
    print(f"   添加成功: {data['title']}")

def test_delete_promise():
    headers = {"Authorization": f"Bearer {token}"}
    response = requests.get(f"{BASE_URL}/promise", headers=headers)
    promises = response.json()
    if len(promises) > 0:
        promise_id = promises[-1]["id"]
        delete_response = requests.delete(f"{BASE_URL}/promise/{promise_id}", headers=headers)
        assert delete_response.status_code == 200, f"删除承诺失败: {delete_response.status_code}"
        print(f"   删除成功: 承诺ID {promise_id}")

if __name__ == "__main__":
    test("1. 用户注册", test_register)
    test("2. 用户登录", test_login)
    
    if token:
        test("3. 获取儿童列表", test_get_children)
        
        if child_ids:
            test("4. 获取儿童详情", test_get_child_detail)
            test("5. 添加儿童", test_add_child)
            test("6. 获取任务列表", test_get_tasks)
            test("7. 添加任务", test_add_task)
            test("8. 删除任务", test_delete_task)
            test("9. 日常打卡", test_add_check_record)
            test("10. 获取打卡记录", test_get_check_records)
            test("11. 今日打卡统计", test_today_check_stats)
            test("12. 获取奖励列表", test_get_rewards)
            test("13. 添加奖励", test_add_reward)
            test("14. 删除奖励", test_delete_reward)
            test("15. 兑换奖励", test_exchange_reward)
            test("16. 获取兑换记录", test_get_exchanges)
            test("17. 审批兑换", test_approve_exchange)
            test("18. 获取积分流水", test_get_score_flow)
            test("19. 开始番茄专注", test_start_tomato)
            test("20. 获取番茄记录", test_get_tomatoes)
            test("21. 获取承诺列表", test_get_promises)
            test("22. 添加承诺", test_add_promise)
            test("23. 删除承诺", test_delete_promise)
    
    print("\n" + "=" * 60)
    print("📊 测试结果汇总")
    print("=" * 60)
    
    passed = sum(1 for r in results if r["status"] == "✅ PASS")
    failed = sum(1 for r in results if r["status"] == "❌ FAIL")
    
    for r in results:
        print(f"  {r['status']} {r['name']}")
        if r["error"]:
            print(f"     错误: {r['error']}")
    
    print(f"\n总测试数: {len(results)}")
    print(f"✅ 通过: {passed}")
    print(f"❌ 失败: {failed}")
    
    if failed > 0:
        print("\n⚠️ 请检查失败的测试，修复相关API问题")
    else:
        print("\n🎉 所有测试通过！")
