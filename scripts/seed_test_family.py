"""生成一套「互相关联」的测试家庭数据，可重复执行。

产出：
  家长账号 13900001111 / 123456
    ├─ 测试宝宝（男孩 6 岁）
    └─ 测试小美（女孩 8 岁）

同时预置任务、打卡记录、积分流水、奖励、兑换申请、番茄记录、亲子承诺、
习惯设置，覆盖「待处理 / 已完成 / 已驳回」等状态，方便逐功能验收。

用法：
  cd BabyGo-backend && ./venv/bin/python ../scripts/seed_test_family.py
  ./venv/bin/python ../scripts/seed_test_family.py --reset   # 只清空并重建
"""
import argparse
import sys
from datetime import datetime, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1] / "BabyGo-backend"
sys.path.insert(0, str(ROOT))

from dotenv import load_dotenv

load_dotenv(ROOT / ".env")

from app.db.session import SessionLocal
from app.models.user import ParentUser
from app.models.child import ChildInfo
from app.models.task import TaskConfig, DailyCheckRecord
from app.models.reward import RewardConfig, RewardExchange, ScoreFlow
from app.models.promise import PromiseRecord
from app.models.tomato import TomatoFocusRecord
from app.models.habit import ChildHabitSetting
from app.models.check_config import CheckRewardConfig
from app.utils.security import get_password_hash

PHONE = "13900001111"
PASSWORD = "123456"
NICKNAME = "测试家长"


def purge(db, parent_id, child_ids):
    """清空该家长名下的全部业务数据，保证脚本可重复执行。"""
    if child_ids:
        db.query(DailyCheckRecord).filter(
            DailyCheckRecord.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(TomatoFocusRecord).filter(
            TomatoFocusRecord.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(ScoreFlow).filter(
            ScoreFlow.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(RewardExchange).filter(
            RewardExchange.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(PromiseRecord).filter(
            PromiseRecord.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(ChildHabitSetting).filter(
            ChildHabitSetting.child_id.in_(child_ids)
        ).delete(synchronize_session=False)
        db.query(ChildInfo).filter(
            ChildInfo.id.in_(child_ids)
        ).delete(synchronize_session=False)
    db.query(TaskConfig).filter(TaskConfig.parent_id == parent_id).delete(
        synchronize_session=False
    )
    db.query(RewardConfig).filter(RewardConfig.parent_id == parent_id).delete(
        synchronize_session=False
    )
    db.query(CheckRewardConfig).filter(
        CheckRewardConfig.parent_id == parent_id
    ).delete(synchronize_session=False)
    db.commit()


def add_flow(db, child, amount, change_type, desc, related_type=None, when=None):
    """写入一条积分流水，并同步孩子余额。"""
    before = float(child.available_score or 0)
    after = before + amount
    child.available_score = after
    if amount > 0:
        child.total_score = float(child.total_score or 0) + amount
    db.add(
        ScoreFlow(
            child_id=child.id,
            change_type=change_type,
            change_amount=amount,
            balance_before=before,
            balance_after=after,
            related_type=related_type,
            description=desc,
            created_at=when or datetime.now(),
        )
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--reset", action="store_true", help="仅重建，不打印提示")
    args = parser.parse_args()

    db = SessionLocal()
    try:
        parent = db.query(ParentUser).filter(ParentUser.phone == PHONE).first()
        if parent:
            child_ids = [
                c.id
                for c in db.query(ChildInfo).filter(ChildInfo.parent_id == parent.id)
            ]
            purge(db, parent.id, child_ids)
            parent.nickname = NICKNAME
            parent.password_hash = get_password_hash(PASSWORD)
            parent.status = True
            parent.is_admin = False
            db.commit()
            print(f"[1/6] 复用已有家长账号 {PHONE}，旧数据已清理")
        else:
            parent = ParentUser(
                phone=PHONE,
                password_hash=get_password_hash(PASSWORD),
                nickname=NICKNAME,
                status=True,
                is_admin=False,
            )
            db.add(parent)
            db.commit()
            print(f"[1/6] 创建家长账号 {PHONE} / {PASSWORD}")

        now = datetime.now()
        today = now.replace(hour=0, minute=0, second=0, microsecond=0)

        # ---------- 孩子 ----------
        baby = ChildInfo(
            parent_id=parent.id,
            name="测试宝宝",
            age=6,
            gender="male",
            available_score=0,
            total_score=0,
            status=True,
        )
        girl = ChildInfo(
            parent_id=parent.id,
            name="测试小美",
            age=8,
            gender="female",
            available_score=0,
            total_score=0,
            status=True,
        )
        db.add_all([baby, girl])
        db.commit()
        print(f"[2/6] 创建孩子：{baby.name}(id={baby.id})、{girl.name}(id={girl.id})")

        # ---------- 任务 ----------
        tasks = [
            TaskConfig(
                parent_id=parent.id,
                child_id=baby.id,
                task_name="自己刷牙",
                task_type="check",
                cycle_type="daily",
                reward_score=3,
                description="早晚各一次，认真刷满两分钟",
                is_active=True,
            ),
            TaskConfig(
                parent_id=parent.id,
                child_id=baby.id,
                task_name="整理书包",
                task_type="check",
                cycle_type="daily",
                reward_score=5,
                description="睡前把第二天要用的书本装好",
                is_active=True,
            ),
            TaskConfig(
                parent_id=parent.id,
                child_id=baby.id,
                task_name="每天读绘本",
                task_type="check",
                cycle_type="daily",
                reward_score=8,
                description="亲子共读 15 分钟",
                is_active=True,
            ),
            TaskConfig(
                parent_id=parent.id,
                child_id=girl.id,
                task_name="练琴 20 分钟",
                task_type="check",
                cycle_type="daily",
                reward_score=10,
                description="音阶 + 一首曲子",
                is_active=True,
            ),
            TaskConfig(
                parent_id=parent.id,
                child_id=girl.id,
                task_name="周末大扫除",
                task_type="check",
                cycle_type="weekend",
                reward_score=15,
                description="整理自己的房间",
                is_active=True,
            ),
        ]
        db.add_all(tasks)
        db.commit()
        print(f"[3/6] 创建 {len(tasks)} 个打卡任务")

        # ---------- 打卡奖励配置 ----------
        configs = [
            ("homework", 5),
            ("snack", 2),
            ("mood", 1),
            ("companion", 3),
        ]
        db.add_all(
            [
                CheckRewardConfig(
                    parent_id=parent.id,
                    check_type=t,
                    reward_score=s,
                    is_active=True,
                )
                for t, s in configs
            ]
        )
        db.commit()

        # ---------- 习惯设置 ----------
        db.add_all(
            [
                ChildHabitSetting(
                    child_id=baby.id,
                    parent_id=parent.id,
                    enabled_types='["homework","snack","mood","companion"]',
                    daily_goal=3,
                    daily_limits='{"homework":3,"snack":2,"mood":5,"companion":2}',
                    encouragement="宝宝今天也要加油哦，妈妈在看着你～",
                    allow_kid_note=True,
                    require_review=False,
                ),
                ChildHabitSetting(
                    child_id=girl.id,
                    parent_id=parent.id,
                    enabled_types='["homework","snack","mood","companion"]',
                    daily_goal=2,
                    daily_limits='{"homework":2,"snack":2,"mood":3,"companion":2}',
                    encouragement="小美是最棒的小学生！",
                    allow_kid_note=True,
                    require_review=False,
                ),
            ]
        )
        db.commit()

        # ---------- 打卡记录 ----------
        checks = [
            DailyCheckRecord(
                child_id=baby.id,
                task_id=tasks[0].id,
                check_type="homework",
                content="今天自己刷牙，刷得很干净",
                check_time=now - timedelta(hours=2),
                score_change=3,
                review_status=0,
                is_synced=True,
            ),
            DailyCheckRecord(
                child_id=baby.id,
                task_id=tasks[1].id,
                check_type="homework",
                content="书包整理好了，作业本和铅笔都放好了",
                check_time=now - timedelta(hours=1),
                score_change=5,
                review_status=0,
                is_synced=True,
            ),
            DailyCheckRecord(
                child_id=baby.id,
                check_type="mood",
                content="心情：开心 · 今天在幼儿园交到新朋友",
                check_time=now - timedelta(minutes=30),
                score_change=1,
                review_status=0,
                is_synced=True,
            ),
            DailyCheckRecord(
                child_id=baby.id,
                task_id=tasks[2].id,
                check_type="homework",
                content="昨天读了《小熊很忙》",
                check_time=today - timedelta(hours=3),
                score_change=8,
                review_status=0,
                is_synced=True,
            ),
            DailyCheckRecord(
                child_id=girl.id,
                task_id=tasks[3].id,
                check_type="homework",
                content="练琴 25 分钟，把《小星星》弹顺了",
                check_time=now - timedelta(hours=3),
                score_change=10,
                review_status=0,
                is_synced=True,
            ),
            DailyCheckRecord(
                child_id=girl.id,
                check_type="companion",
                content="陪奶奶散步 20 分钟",
                check_time=now - timedelta(hours=5),
                score_change=3,
                review_status=0,
                is_synced=True,
            ),
        ]
        db.add_all(checks)
        db.commit()
        print(f"[4/6] 创建 {len(checks)} 条打卡记录")

        # ---------- 积分流水（余额与流水保持一致） ----------
        add_flow(db, baby, 3, "check", "打卡奖励：自己刷牙", "daily_check", now - timedelta(hours=2))
        add_flow(db, baby, 5, "check", "打卡奖励：整理书包", "daily_check", now - timedelta(hours=1))
        add_flow(db, baby, 1, "check", "打卡奖励：心情记录", "daily_check", now - timedelta(minutes=30))
        add_flow(db, baby, 8, "check", "打卡奖励：每天读绘本", "daily_check", today - timedelta(hours=3))
        add_flow(db, baby, 20, "adjust", "家长奖励：这周表现很棒", "manual", today - timedelta(days=1))
        add_flow(db, baby, 15, "adjust", "家长奖励：主动帮妈妈做家务", "manual", today - timedelta(days=3))
        add_flow(db, baby, -7, "exchange", "兑换：一颗小糖果", "reward_exchange", today - timedelta(days=2))

        add_flow(db, girl, 10, "check", "打卡奖励：练琴 20 分钟", "daily_check", now - timedelta(hours=3))
        add_flow(db, girl, 3, "check", "打卡奖励：陪奶奶散步", "daily_check", now - timedelta(hours=5))
        add_flow(db, girl, 30, "adjust", "家长奖励：期中考试进步", "manual", today - timedelta(days=4))
        add_flow(db, girl, 40, "adjust", "家长奖励：连续一周按时睡觉", "manual", today - timedelta(days=6))
        db.commit()
        print(
            "[5/6] 积分流水完成：%s %.0f 星、%s %.0f 星"
            % (baby.name, float(baby.available_score), girl.name, float(girl.available_score))
        )

        # ---------- 奖励 ----------
        rewards = [
            RewardConfig(
                parent_id=parent.id,
                reward_name="看一集动画片",
                required_score=20,
                description="周末可以看一集喜欢的动画",
                is_active=True,
            ),
            RewardConfig(
                parent_id=parent.id,
                reward_name="去公园玩半天",
                required_score=40,
                description="和爸爸妈妈一起去公园",
                is_active=True,
            ),
            RewardConfig(
                parent_id=parent.id,
                reward_name="挑一个小玩具",
                required_score=80,
                description="自己挑选一个 50 元以内的小玩具",
                is_active=True,
            ),
        ]
        db.add_all(rewards)
        db.commit()

        # ---------- 兑换申请 ----------
        exchanges = [
            # 测试宝宝：待审批（家长端会出现待办）
            RewardExchange(
                child_id=baby.id,
                reward_id=rewards[0].id,
                status=1,
                apply_time=now - timedelta(minutes=15),
                remark="我想周末看动画片",
            ),
            # 测试小美：已通过（验证历史记录）
            RewardExchange(
                child_id=girl.id,
                reward_id=rewards[1].id,
                status=2,
                apply_time=today - timedelta(days=1, hours=2),
                approve_time=today - timedelta(days=1),
                remark="同意，周六上午去",
            ),
        ]
        db.add_all(exchanges)
        db.commit()

        # ---------- 番茄记录 ----------
        tomatos = [
            TomatoFocusRecord(
                child_id=baby.id,
                task_id=tasks[2].id,
                start_time=now - timedelta(hours=4),
                plan_end_time=now - timedelta(hours=4) + timedelta(minutes=25),
                real_end_time=now - timedelta(hours=4) + timedelta(minutes=25),
                focus_status=2,
                score=8,
                device_type="web",
                is_synced=True,
            ),
            TomatoFocusRecord(
                child_id=baby.id,
                task_id=tasks[1].id,
                start_time=now - timedelta(hours=6),
                plan_end_time=now - timedelta(hours=6) + timedelta(minutes=25),
                real_end_time=now - timedelta(hours=6) + timedelta(minutes=11),
                focus_status=3,
                score=0,
                device_type="web",
                is_synced=True,
            ),
            TomatoFocusRecord(
                child_id=girl.id,
                task_id=tasks[3].id,
                start_time=now - timedelta(hours=3),
                plan_end_time=now - timedelta(hours=3) + timedelta(minutes=25),
                real_end_time=now - timedelta(hours=3) + timedelta(minutes=25),
                focus_status=2,
                score=10,
                device_type="web",
                is_synced=True,
            ),
        ]
        db.add_all(tomatos)
        db.commit()

        # ---------- 亲子承诺 ----------
        promises = [
            PromiseRecord(
                parent_id=parent.id,
                child_id=baby.id,
                title="每天自己整理书包",
                content="睡前把第二天要用的书和文具装进书包，不用妈妈提醒。",
                reward_rule="连续做到 5 天，周末去公园玩。",
                status=1,
                kid_accepted=False,
                start_date=today,
                end_date=today + timedelta(days=7),
            ),
            PromiseRecord(
                parent_id=parent.id,
                child_id=baby.id,
                title="吃饭不看电视",
                content="吃饭时间专心吃饭，不看电视也不玩平板。",
                reward_rule="做到一周，奖励一次动画片。",
                status=1,
                kid_accepted=True,
                kid_accepted_at=today - timedelta(days=1),
                start_date=today - timedelta(days=2),
                end_date=today + timedelta(days=5),
            ),
            PromiseRecord(
                parent_id=parent.id,
                child_id=girl.id,
                title="每天练琴 20 分钟",
                content="放学回家先练琴，再写作业。",
                reward_rule="坚持一个月，可以挑一本喜欢的书。",
                status=1,
                kid_accepted=False,
                start_date=today,
                end_date=today + timedelta(days=30),
            ),
        ]
        db.add_all(promises)
        db.commit()
        print("[6/6] 奖励、兑换、番茄、承诺数据已就绪")

        print("")
        print("=" * 56)
        print("测试家庭已生成")
        print("=" * 56)
        print(f"家长账号 : {PHONE}")
        print(f"登录密码 : {PASSWORD}")
        print(f"名下孩子 : 测试宝宝(id={baby.id})、测试小美(id={girl.id})")
        print(f"宝宝星星 : {float(baby.available_score):.0f}")
        print(f"小美星星 : {float(girl.available_score):.0f}")
        print("待办事项 : 1 条兑换待审批、2 条承诺待孩子确认")
    finally:
        db.close()


if __name__ == "__main__":
    main()
