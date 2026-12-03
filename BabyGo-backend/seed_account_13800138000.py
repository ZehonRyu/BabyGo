"""给账号 13800138000（parent_id=1）补充测试宝贝与业务数据。

幂等：重复运行不会产生重复行。运行方式：
    cd BabyGo-backend && ./venv/bin/python seed_account_13800138000.py
"""
import sys
import os
from datetime import datetime, timedelta

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import pymysql
from app.utils.security import get_password_hash

DB = dict(
    host="127.0.0.1",
    user="babygo",
    password="babygo123",
    database="babygo_db",
    charset="utf8mb4",
    cursorclass=pymysql.cursors.DictCursor,
)

PARENT_ID = 1
NOW = datetime.now().replace(microsecond=0)


def exists(cur, table, where, args):
    cur.execute(f"SELECT 1 FROM {table} WHERE {where} LIMIT 1", args)
    return cur.fetchone() is not None


def main():
    conn = pymysql.connect(**DB)
    cur = conn.cursor()
    print("=" * 60)
    print("补充账号 13800138000 的测试数据")
    print("=" * 60)

    # 1. 新增宝贝
    new_children = [
        ("廖子航", 7, "male", 45, 90),
        ("廖子涵", 5, "female", 20, 50),
        ("廖子悦", 8, "female", 76, 120),
    ]
    child_ids = {}
    for name, age, gender, available, total in new_children:
        if exists(cur, "child_info", "parent_id=%s AND name=%s", (PARENT_ID, name)):
            cur.execute("SELECT id FROM child_info WHERE parent_id=%s AND name=%s", (PARENT_ID, name))
            child_ids[name] = cur.fetchone()["id"]
            print(f"  宝贝 {name} 已存在，跳过")
            continue
        cur.execute(
            "INSERT INTO child_info (parent_id,name,age,gender,available_score,total_score,status,created_at,updated_at) "
            "VALUES (%s,%s,%s,%s,%s,%s,1,%s,%s)",
            (PARENT_ID, name, age, gender, available, total, NOW, NOW),
        )
        child_ids[name] = cur.lastrowid
        print(f"  新增宝贝 {name}（{age}岁，{available}星）")

    cur.execute("SELECT id,name FROM child_info WHERE parent_id=%s", (PARENT_ID,))
    all_children = cur.fetchall()
    main_child = next((c for c in all_children if c["name"] == "廖子晴"), None)
    if not main_child:
        print("  未找到廖子晴，中止")
        conn.close()
        return
    main_id = main_child["id"]

    # 2. 家长通用任务 + 奖励 + 打卡奖励配置
    tasks = [
        ("完成作业", 10, "每天完成当天全部作业"),
        ("阅读绘本", 5, "阅读绘本 30 分钟"),
        ("按时起床", 5, "每天 7:00 前起床"),
        ("自己刷牙", 5, "早晚刷牙洗脸"),
        ("整理房间", 5, "整理自己的房间"),
        ("练钢琴", 8, "练琴 30 分钟"),
        ("户外活动", 10, "户外活动 1 小时"),
        ("早睡", 5, "晚上 9:30 前睡觉"),
    ]
    task_map = {}
    for name, score, desc in tasks:
        if not exists(cur, "task_config", "parent_id=%s AND task_name=%s", (PARENT_ID, name)):
            cur.execute(
                "INSERT INTO task_config (parent_id,child_id,task_name,task_type,cycle_type,reward_score,penalty_score,description,is_active,created_at,updated_at) "
                "VALUES (%s,NULL,%s,'check','daily',%s,0,%s,1,%s,%s)",
                (PARENT_ID, name, score, desc, NOW, NOW),
            )
            print(f"  新增任务 {name} (+{score})")
        cur.execute("SELECT id FROM task_config WHERE parent_id=%s AND task_name=%s", (PARENT_ID, name))
        task_map[name] = cur.fetchone()["id"]

    rewards = [
        ("看动画片", 20, "可以看 30 分钟动画片"),
        ("吃零食", 10, "可以吃一份零食"),
        ("买玩具", 100, "可以买一个喜欢的玩具"),
        ("周末出游", 200, "周末全家出去玩"),
        ("额外游戏时间", 30, "可以多玩 30 分钟游戏"),
    ]
    reward_map = {}
    for name, cost, desc in rewards:
        if not exists(cur, "reward_config", "parent_id=%s AND reward_name=%s", (PARENT_ID, name)):
            cur.execute(
                "INSERT INTO reward_config (parent_id,reward_name,required_score,description,is_active,created_at,updated_at) "
                "VALUES (%s,%s,%s,%s,1,%s,%s)",
                (PARENT_ID, name, cost, desc, NOW, NOW),
            )
            print(f"  新增奖励 {name} ({cost}星)")
        cur.execute("SELECT id FROM reward_config WHERE parent_id=%s AND reward_name=%s", (PARENT_ID, name))
        reward_map[name] = cur.fetchone()["id"]

    for check_type, score in [("homework", 5), ("snack", 2), ("mood", 3), ("companion", 5), ("reading", 5)]:
        if not exists(cur, "check_reward_config", "parent_id=%s AND check_type=%s", (PARENT_ID, check_type)):
            cur.execute(
                "INSERT INTO check_reward_config (parent_id,check_type,reward_score,is_active,created_at,updated_at) "
                "VALUES (%s,%s,%s,1,%s,%s)",
                (PARENT_ID, check_type, score, NOW, NOW),
            )
            print(f"  新增打卡配置 {check_type} (+{score})")

    # 3. 所有宝贝的习惯设置
    for c in all_children:
        if not exists(cur, "child_habit_setting", "child_id=%s", (c["id"],)):
            cur.execute(
                "INSERT INTO child_habit_setting (child_id,parent_id,enabled_types,daily_goal,daily_limits,encouragement,allow_kid_note,require_review,created_at,updated_at) "
                "VALUES (%s,%s,%s,3,%s,'你真棒，继续加油！',1,0,%s,%s)",
                (
                    c["id"], PARENT_ID,
                    '["homework","snack","mood","companion"]',
                    '{"homework":3,"snack":2,"mood":5,"companion":2}',
                    NOW, NOW,
                ),
            )
            print(f"  新增习惯设置 {c['name']}")

    # 4. 廖子晴：近 14 天打卡记录（覆盖各类型，且今日有记录）
    check_plan = [
        ("完成作业", "homework"),
        ("阅读绘本", "homework"),
        ("按时起床", "companion"),
        ("自己刷牙", "companion"),
        ("练钢琴", "homework"),
        ("户外活动", "companion"),
        ("整理房间", "homework"),
    ]
    check_count = 0
    for day in range(14):
        check_date = (NOW - timedelta(days=day)).date()
        # 每天 2-3 条，周末少一点
        count = 3 if day % 3 != 0 else 2
        for idx in range(count):
            task_name, check_type = check_plan[(day + idx) % len(check_plan)]
            check_time = datetime.combine(check_date, datetime.min.time()) + timedelta(hours=8 + idx * 4, minutes=30)
            cur.execute(
                "SELECT 1 FROM daily_check_record d JOIN task_config t ON d.task_id=t.id "
                "WHERE d.child_id=%s AND t.task_name=%s AND DATE(d.check_time)=%s LIMIT 1",
                (main_id, task_name, check_date),
            )
            if cur.fetchone():
                continue
            cur.execute(
                "INSERT INTO daily_check_record (child_id,task_id,check_type,content,check_time,score_change,is_synced,review_status,created_at) "
                "VALUES (%s,%s,%s,%s,%s,%s,1,1,%s)",
                (main_id, task_map[task_name], check_type, f"{task_name}完成打卡", check_time,
                 next(t[1] for t in tasks if t[0] == task_name), check_time),
            )
            check_count += 1
    print(f"  廖子晴新增打卡记录 {check_count} 条")

    # 5. 廖子晴：番茄专注记录（近 10 天，每天 1 条）
    tomato_count = 0
    for day in range(10):
        start = (NOW - timedelta(days=day)).replace(hour=19, minute=30, second=0)
        if exists(cur, "tomato_focus_record", "child_id=%s AND start_time=%s", (main_id, start)):
            continue
        cur.execute(
            "INSERT INTO tomato_focus_record (child_id,task_id,start_time,plan_end_time,real_end_time,focus_status,score,device_type,lock_status,is_synced,created_at,updated_at) "
            "VALUES (%s,%s,%s,%s,%s,2,5.00,'android',0,1,%s,%s)",
            (main_id, task_map["完成作业"], start, start + timedelta(minutes=25), start + timedelta(minutes=25), NOW, NOW),
        )
        tomato_count += 1
    print(f"  廖子晴新增番茄记录 {tomato_count} 条")

    # 6. 廖子晴：承诺
    promises = [
        ("学习小约定", "我承诺每天先完成作业再玩", "坚持一周奖励 20 颗星", "违反一次扣 5 颗星"),
        ("早睡小约定", "我承诺晚上 9:30 前上床睡觉", "坚持一周奖励 15 颗星", "晚睡一次扣 3 颗星"),
        ("阅读小约定", "我承诺每天读 30 分钟绘本", "坚持一周奖励 15 颗星", "偷懒一次扣 3 颗星"),
    ]
    for title, content, reward_rule, penalty_rule in promises:
        if exists(cur, "promise_record", "parent_id=%s AND child_id=%s AND title=%s", (PARENT_ID, main_id, title)):
            continue
        cur.execute(
            "INSERT INTO promise_record (parent_id,child_id,title,content,reward_rule,penalty_rule,status,start_date,end_date,kid_accepted,created_at,updated_at) "
            "VALUES (%s,%s,%s,%s,%s,%s,1,%s,%s,1,%s,%s)",
            (PARENT_ID, main_id, title, content, reward_rule, penalty_rule,
             NOW - timedelta(days=10), NOW + timedelta(days=20), NOW, NOW),
        )
        print(f"  新增承诺 {title}")

    # 7. 廖子晴：兑换记录（1 条待审批 + 1 条已通过）
    for reward_name, status in [("看动画片", 1), ("吃零食", 2)]:
        rid = reward_map[reward_name]
        if not exists(cur, "reward_exchange", "child_id=%s AND reward_id=%s AND status=%s", (main_id, rid, status)):
            cur.execute(
                "INSERT INTO reward_exchange (child_id,reward_id,status,apply_time,remark) VALUES (%s,%s,%s,%s,%s)",
                (main_id, rid, status, NOW - timedelta(days=2), "测试数据"),
            )
            print(f"  新增兑换记录 {reward_name}（状态 {status}）")

    # 8. 廖子晴：积分流水（余额连续，最终 128 星）
    flows = [
        ("reward", 10, "完成作业奖励"),
        ("reward", 5, "阅读绘本打卡"),
        ("reward", 15, "专注 25 分钟奖励"),
        ("spend", -20, "兑换看动画片"),
        ("reward", 10, "帮妈妈做家务"),
        ("reward", 8, "练钢琴打卡"),
        ("reward", 12, "户外活动奖励"),
        ("spend", -10, "兑换吃零食"),
        ("reward", 5, "按时起床打卡"),
        ("reward", 10, "整理房间奖励"),
        ("reward", 15, "一周表现优秀奖励"),
        ("reward", 20, "承诺达成奖励"),
        ("reward", 18, "阅读打卡累计奖励"),
        ("reward", 30, "家长特别奖励"),
    ]
    balance = 0.0
    flow_count = 0
    for i, (change_type, amount, desc) in enumerate(flows):
        created = NOW - timedelta(days=len(flows) - 1 - i, hours=1)
        if exists(cur, "score_flow", "child_id=%s AND description=%s AND DATE(created_at)=%s", (main_id, desc, created.date())):
            balance += amount
            continue
        before = balance
        balance += amount
        cur.execute(
            "INSERT INTO score_flow (child_id,change_type,change_amount,balance_before,balance_after,related_type,description,created_at) "
            "VALUES (%s,%s,%s,%s,%s,NULL,%s,%s)",
            (main_id, change_type, float(amount), float(before), float(balance), desc, created),
        )
        flow_count += 1
    cur.execute("UPDATE child_info SET available_score=%s, total_score=%s WHERE id=%s", (round(balance, 2), 260, main_id))
    print(f"  廖子晴新增积分流水 {flow_count} 条，最终余额 {balance:g} 星")

    conn.commit()
    print("=" * 60)
    cur.execute("SELECT COUNT(*) n FROM child_info WHERE parent_id=%s", (PARENT_ID,))
    print(f"完成。家长 13800138000 名下宝贝总数：{cur.fetchone()['n']}")
    print("廖子晴 id:", main_id)
    conn.close()


if __name__ == "__main__":
    main()
