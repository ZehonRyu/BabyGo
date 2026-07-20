import sys
import os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from datetime import datetime, timedelta
from sqlalchemy.orm import Session
from app.db.session import get_db
from app.models.user import ParentUser
from app.models.child import ChildInfo
from app.models.task import TaskConfig, DailyCheckRecord
from app.models.reward import RewardConfig, RewardExchange, ScoreFlow
from app.models.tomato import TomatoFocusRecord
from app.models.promise import PromiseRecord
from app.models.check_config import CheckRewardConfig
from app.utils.security import get_password_hash

def create_parent(db: Session, phone: str, password: str, nickname: str = "家长") -> ParentUser:
    existing = db.query(ParentUser).filter(ParentUser.phone == phone).first()
    if existing:
        print(f"   家长 {phone} 已存在，跳过")
        return existing
    
    parent = ParentUser(
        phone=phone,
        password_hash=get_password_hash(password),
        nickname=nickname,
        status=True,
        is_admin=False
    )
    db.add(parent)
    db.commit()
    db.refresh(parent)
    print(f"   创建家长: {nickname} ({phone})")
    return parent

def create_child(db: Session, parent_id: int, name: str, age: int = 6) -> ChildInfo:
    existing = db.query(ChildInfo).filter(
        ChildInfo.parent_id == parent_id,
        ChildInfo.name == name
    ).first()
    if existing:
        print(f"   儿童 {name} 已存在，跳过")
        return existing
    
    child = ChildInfo(
        parent_id=parent_id,
        name=name,
        age=age,
        available_score=50.00,
        total_score=100.00,
        status=True
    )
    db.add(child)
    db.commit()
    db.refresh(child)
    print(f"   创建儿童: {name}, {age}岁")
    return child

def create_tasks(db: Session, parent_id: int):
    tasks = [
        {"task_name": "按时起床", "task_type": "check", "cycle_type": "daily", "reward_score": 5, "description": "每天7:00前起床"},
        {"task_name": "完成作业", "task_type": "check", "cycle_type": "daily", "reward_score": 10, "description": "完成当天全部作业"},
        {"task_name": "阅读绘本", "task_type": "check", "cycle_type": "daily", "reward_score": 5, "description": "阅读绘本30分钟"},
        {"task_name": "整理房间", "task_type": "check", "cycle_type": "daily", "reward_score": 5, "description": "整理自己的房间"},
        {"task_name": "刷牙洗脸", "task_type": "check", "cycle_type": "daily", "reward_score": 5, "description": "早晚刷牙洗脸"},
        {"task_name": "户外活动", "task_type": "check", "cycle_type": "weekday", "reward_score": 10, "description": "每天户外活动1小时"},
        {"task_name": "做家务", "task_type": "check", "cycle_type": "weekend", "reward_score": 15, "description": "周末帮忙做家务"},
        {"task_name": "早睡", "task_type": "check", "cycle_type": "daily", "reward_score": 5, "description": "晚上9:30前睡觉"},
    ]
    
    for task_data in tasks:
        existing = db.query(TaskConfig).filter(
            TaskConfig.parent_id == parent_id,
            TaskConfig.task_name == task_data["task_name"]
        ).first()
        if existing:
            print(f"   任务 '{task_data['task_name']}' 已存在，跳过")
            continue
        
        task = TaskConfig(
            parent_id=parent_id,
            child_id=None,
            **task_data,
            is_active=True
        )
        db.add(task)
        db.commit()
        db.refresh(task)
        print(f"   创建任务: {task_data['task_name']} (+{task_data['reward_score']}积分)")

def create_rewards(db: Session, parent_id: int):
    rewards = [
        {"reward_name": "看动画片", "required_score": 20, "description": "可以看30分钟动画片"},
        {"reward_name": "买玩具", "required_score": 100, "description": "可以买一个喜欢的玩具"},
        {"reward_name": "吃零食", "required_score": 10, "description": "可以吃一份零食"},
        {"reward_name": "周末出游", "required_score": 200, "description": "周末全家出去玩"},
        {"reward_name": "额外游戏时间", "required_score": 30, "description": "可以多玩30分钟游戏"},
    ]
    
    for reward_data in rewards:
        existing = db.query(RewardConfig).filter(
            RewardConfig.parent_id == parent_id,
            RewardConfig.reward_name == reward_data["reward_name"]
        ).first()
        if existing:
            print(f"   奖励 '{reward_data['reward_name']}' 已存在，跳过")
            continue
        
        reward = RewardConfig(
            parent_id=parent_id,
            **reward_data,
            is_active=True
        )
        db.add(reward)
        db.commit()
        db.refresh(reward)
        print(f"   创建奖励: {reward_data['reward_name']} ({reward_data['required_score']}积分)")

def create_promises(db: Session, parent_id: int, child_ids: list):
    promises = [
        {
            "title": "学习承诺",
            "content": "我承诺每天完成作业后再玩游戏",
            "reward_rule": "坚持一周奖励20颗星星",
            "penalty_rule": "违反一次扣5颗星星",
            "status": 1
        },
        {
            "title": "健康承诺",
            "content": "我承诺每天按时吃饭，不挑食",
            "reward_rule": "坚持一周奖励15颗星星",
            "penalty_rule": "挑食一次扣3颗星星",
            "status": 1
        },
    ]
    
    for child_id in child_ids[:1]:
        for promise_data in promises:
            existing = db.query(PromiseRecord).filter(
                PromiseRecord.parent_id == parent_id,
                PromiseRecord.child_id == child_id,
                PromiseRecord.title == promise_data["title"]
            ).first()
            if existing:
                print(f"   承诺 '{promise_data['title']}' 已存在，跳过")
                continue
            
            promise = PromiseRecord(
                parent_id=parent_id,
                child_id=child_id,
                start_date=datetime.now() - timedelta(days=7),
                end_date=datetime.now() + timedelta(days=21),
                **promise_data
            )
            db.add(promise)
            db.commit()
            db.refresh(promise)
            print(f"   创建承诺: {promise_data['title']}")

def create_check_records(db: Session, child_ids: list, parent_id: int):
    tasks = db.query(TaskConfig).filter(TaskConfig.parent_id == parent_id).all()
    if not tasks:
        print("   没有任务，跳过创建打卡记录")
        return
    
    for child_id in child_ids[:2]:
        today = datetime.now().replace(hour=0, minute=0, second=0, microsecond=0)
        
        for i in range(7):
            check_date = today - timedelta(days=i)
            
            for task in tasks[:3]:
                existing = db.query(DailyCheckRecord).filter(
                    DailyCheckRecord.child_id == child_id,
                    DailyCheckRecord.task_id == task.id,
                    DailyCheckRecord.check_time >= check_date,
                    DailyCheckRecord.check_time < check_date + timedelta(days=1)
                ).first()
                if existing:
                    continue
                
                check_time = check_date + timedelta(hours=8 + i, minutes=30)
                record = DailyCheckRecord(
                    child_id=child_id,
                    task_id=task.id,
                    check_type="check",
                    content=f"{task.task_name}打卡",
                    check_time=check_time,
                    score_change=task.reward_score,
                    is_synced=True
                )
                db.add(record)
        
        db.commit()
        child = db.query(ChildInfo).filter(ChildInfo.id == child_id).first()
        print(f"   创建打卡记录: 儿童 {child.name}，最近7天每天3次")

def create_check_reward_configs(db: Session, parent_id: int):
    configs = [
        {"check_type": "homework", "reward_score": 5},
        {"check_type": "snack", "reward_score": 2},
        {"check_type": "mood", "reward_score": 3},
        {"check_type": "companion", "reward_score": 5},
        {"check_type": "reading", "reward_score": 5},
    ]
    
    for config_data in configs:
        existing = db.query(CheckRewardConfig).filter(
            CheckRewardConfig.parent_id == parent_id,
            CheckRewardConfig.check_type == config_data["check_type"]
        ).first()
        if existing:
            print(f"   打卡奖励配置 '{config_data['check_type']}' 已存在，跳过")
            continue
        
        config = CheckRewardConfig(
            parent_id=parent_id,
            **config_data,
            is_active=True
        )
        db.add(config)
        db.commit()
        db.refresh(config)
        print(f"   创建打卡奖励配置: {config_data['check_type']} (+{config_data['reward_score']}星星)")

def create_score_flows(db: Session, child_ids: list):
    flow_types = [
        ("reward", 10, "完成任务奖励"),
        ("reward", 5, "打卡奖励"),
        ("reward", 15, "专注奖励"),
        ("spend", -20, "兑换奖励"),
        ("reward", 10, "完成任务奖励"),
    ]
    
    for child_id in child_ids[:2]:
        child = db.query(ChildInfo).filter(ChildInfo.id == child_id).first()
        if not child:
            continue
        
        balance = float(child.available_score)
        today = datetime.now()
        
        for i, (change_type, amount, desc) in enumerate(flow_types):
            existing = db.query(ScoreFlow).filter(
                ScoreFlow.child_id == child_id,
                ScoreFlow.description == desc,
                ScoreFlow.created_at >= today - timedelta(days=i),
                ScoreFlow.created_at < today - timedelta(days=i) + timedelta(days=1)
            ).first()
            if existing:
                continue
            
            balance_before = balance
            balance += amount
            balance_after = balance
            
            flow = ScoreFlow(
                child_id=child_id,
                change_type=change_type,
                change_amount=amount,
                balance_before=balance_before,
                balance_after=balance_after,
                description=desc,
                created_at=today - timedelta(days=i)
            )
            db.add(flow)
        
        db.commit()
        print(f"   创建积分流水: 儿童 {child.name}")

def create_tomato_records(db: Session, child_ids: list, parent_id: int):
    tasks = db.query(TaskConfig).filter(TaskConfig.parent_id == parent_id).all()
    if not tasks:
        print("   没有任务，跳过创建番茄记录")
        return
    
    for child_id in child_ids[:1]:
        child = db.query(ChildInfo).filter(ChildInfo.id == child_id).first()
        if not child:
            continue
        
        today = datetime.now()
        
        for i in range(5):
            start_time = today - timedelta(days=i, hours=15)
            plan_end_time = start_time + timedelta(minutes=25)
            real_end_time = plan_end_time
            
            record = TomatoFocusRecord(
                child_id=child_id,
                task_id=tasks[0].id,
                start_time=start_time,
                plan_end_time=plan_end_time,
                real_end_time=real_end_time,
                focus_status=2,
                score=5.00,
                device_type="web",
                lock_status=False,
                is_synced=True
            )
            db.add(record)
        
        db.commit()
        print(f"   创建番茄记录: 儿童 {child.name}，最近5天每天1次")

def create_exchange_record(db: Session, parent_id: int, child_ids: list):
    rewards = db.query(RewardConfig).filter(RewardConfig.parent_id == parent_id).all()
    if not rewards or not child_ids:
        print("   没有奖励或儿童，跳过创建兑换记录")
        return
    
    child_id = child_ids[0]
    reward_id = rewards[0].id
    
    existing = db.query(RewardExchange).filter(
        RewardExchange.child_id == child_id,
        RewardExchange.reward_id == reward_id,
        RewardExchange.status == 1
    ).first()
    
    if existing:
        print("   待审批兑换记录已存在，跳过")
        return
    
    exchange = RewardExchange(
        child_id=child_id,
        reward_id=reward_id,
        status=1,
        apply_time=datetime.now(),
        remark=None
    )
    db.add(exchange)
    db.commit()
    db.refresh(exchange)
    
    child = db.query(ChildInfo).filter(ChildInfo.id == child_id).first()
    reward = db.query(RewardConfig).filter(RewardConfig.id == reward_id).first()
    print(f"   创建兑换记录: 儿童 {child.name} 兑换 {reward.reward_name} (待审批)")

def main():
    print("=" * 60)
    print("🌱 初始化种子数据")
    print("=" * 60)
    
    db: Session = next(get_db())
    
    try:
        print("\n1. 创建家长账号")
        parent = create_parent(db, "13800138001", "123456", "测试家长")
        
        print("\n2. 创建儿童")
        children = [
            create_child(db, parent.id, "小明", 6),
            create_child(db, parent.id, "小红", 5),
            create_child(db, parent.id, "小华", 7),
        ]
        child_ids = [c.id for c in children]
        
        print("\n3. 创建任务")
        create_tasks(db, parent.id)
        
        print("\n4. 创建奖励")
        create_rewards(db, parent.id)
        
        print("\n5. 创建承诺")
        create_promises(db, parent.id, child_ids)
        
        print("\n6. 创建打卡记录")
        create_check_records(db, child_ids, parent.id)
        
        print("\n7. 创建打卡奖励配置")
        create_check_reward_configs(db, parent.id)
        
        print("\n8. 创建积分流水")
        create_score_flows(db, child_ids)
        
        print("\n9. 创建番茄专注记录")
        create_tomato_records(db, child_ids, parent.id)
        
        print("\n10. 创建兑换记录")
        create_exchange_record(db, parent.id, child_ids)
        
        print("\n" + "=" * 60)
        print("🎉 种子数据初始化完成！")
        print("=" * 60)
        print(f"   家长账号: 13800138001 / 123456")
        print(f"   儿童数量: {len(children)}")
        print("=" * 60)
        
    except Exception as e:
        db.rollback()
        print(f"\n❌ 初始化失败: {e}")
        import traceback
        traceback.print_exc()
    finally:
        db.close()

if __name__ == "__main__":
    main()
