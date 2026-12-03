import unittest

from app.services.assistant_policy import (
    KID_SCORE_ADJUST_HINT,
    apply_aliases,
    is_kid_role,
    is_score_adjust_step,
    refuse_kid_score_adjust,
    session_role,
)


class SessionRoleTests(unittest.TestCase):
    def test_kid_aliases(self):
        self.assertTrue(is_kid_role("kid"))
        self.assertTrue(is_kid_role("child"))
        self.assertTrue(is_kid_role("KID"))
        self.assertFalse(is_kid_role("parent"))
        self.assertFalse(is_kid_role("admin"))
        self.assertEqual(session_role(None), "parent")
        self.assertEqual(session_role("admin"), "admin")


class AliasApplicationTests(unittest.TestCase):
    def test_longer_phrase_wins(self):
        text = "我阅读绘本啦"
        aliases = {"阅读": "练钢琴", "阅读绘本": "整理书包"}
        self.assertEqual(apply_aliases(text, aliases), "我整理书包啦")

    def test_alias_applied_before_rule_matching(self):
        # 高置信度规则会跳过模型；改写后原文里应出现目标任务名
        rewritten = apply_aliases("我阅读完了", {"阅读": "练钢琴"})
        self.assertIn("练钢琴", rewritten)
        self.assertNotIn("阅读", rewritten)

    def test_empty_aliases_noop(self):
        self.assertEqual(apply_aliases("我作业写完啦", {}), "我作业写完啦")
        self.assertEqual(apply_aliases("我作业写完啦", None), "我作业写完啦")


class KidScoreAdjustTests(unittest.TestCase):
    def test_refuse_strips_action(self):
        step = {
            "intent": "adjust_score",
            "can_execute": True,
            "action": {"type": "adjust_score", "child_id": 1, "delta": 5},
            "say": "要加 5 颗星吗？",
            "score_text": "+5 星",
        }
        refused = refuse_kid_score_adjust(step)
        self.assertFalse(refused["can_execute"])
        self.assertIsNone(refused["action"])
        self.assertEqual(refused["hint"], KID_SCORE_ADJUST_HINT)
        self.assertIn("爸爸妈妈", refused["say"])
        # 原步骤不被原地改写
        self.assertTrue(step["can_execute"])
        self.assertIsNotNone(step["action"])

    def test_detect_score_adjust(self):
        self.assertTrue(is_score_adjust_step({"intent": "adjust_score"}))
        self.assertTrue(is_score_adjust_step({"action": {"type": "adjust_score"}}))
        self.assertFalse(is_score_adjust_step({"intent": "check_in"}))


if __name__ == "__main__":
    unittest.main()
