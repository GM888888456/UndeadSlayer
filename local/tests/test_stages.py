"""关卡系统测试：数据自检、解锁链、极限模式倍率、BOSS 关、波次合法性。"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.stages import (available_stages, build_wave, is_unlocked,
                         load_enemies, load_stages, validate_all)


class StageTest(unittest.TestCase):
    def setUp(self):
        self.stages = load_stages()
        self.enemies = load_enemies()

    # ---- 数据完整性 ----
    def test_data_self_check_passes(self):
        self.assertEqual(validate_all(), [])

    def test_expected_stages_exist(self):
        for sid in ["s1", "s2", "s3", "s4", "s5", "s6",
                    "b1", "b2", "b3", "fb_ancient_battle",
                    "s1x", "s2x", "s3x", "s4x", "s5x", "s6x", "b3x"]:
            self.assertIn(sid, self.stages, f"缺少关卡 {sid}")

    def test_waves_non_empty_and_references_valid(self):
        for st in self.stages.values():
            self.assertTrue(st.waves, f"{st.id} 无波次")
            for wave in st.waves:
                self.assertTrue(wave, f"{st.id} 有空波次")
                for group in wave:
                    self.assertIn(group["enemy"], self.enemies)

    # ---- 解锁链 ----
    def test_initial_unlock(self):
        cleared = []
        self.assertTrue(is_unlocked("s1", cleared))            # 起点
        self.assertTrue(is_unlocked("fb_ancient_battle", cleared))  # 副本常驻
        self.assertFalse(is_unlocked("s2", cleared))
        self.assertFalse(is_unlocked("b1", cleared))
        self.assertFalse(is_unlocked("s1x", cleared))          # 极限需先通关主线

    def test_main_chain_unlock(self):
        cleared = ["s1"]
        self.assertTrue(is_unlocked("s2", cleared))
        self.assertFalse(is_unlocked("b1", cleared))           # b1 需 s2
        cleared = ["s1", "s2"]
        self.assertTrue(is_unlocked("b1", cleared))
        cleared = ["s1", "s2", "b1"]
        self.assertTrue(is_unlocked("s3", cleared))
        cleared = ["s6"]
        self.assertTrue(is_unlocked("b3", cleared))
        cleared = ["b3"]
        self.assertTrue(is_unlocked("b3x", cleared))

    def test_available_stages_reflects_progress(self):
        avail = {s.id for s in available_stages([])}
        self.assertEqual(avail, {"s1", "fb_ancient_battle"})
        avail = {s.id for s in available_stages(["s1", "s2"])}
        self.assertIn("s2", avail)
        self.assertIn("b1", avail)
        self.assertNotIn("s3", avail)

    # ---- 极限模式 ----
    def test_extreme_multiplier_applied(self):
        normal = build_wave(self.stages["s1"], 0)
        extreme = build_wave(self.stages["s1x"], 0)
        self.assertEqual(len(normal), len(extreme))
        for n, x in zip(normal, extreme):
            self.assertEqual(x.max_hp, int(n.max_hp * 2.2))
            self.assertEqual(x.attack, int(n.attack * 1.5))
            self.assertEqual(x.defense, int(n.defense * 1.3))
            self.assertEqual(x.gold_reward, n.gold_reward * 2)
            self.assertEqual(x.exp_reward, n.exp_reward * 2)

    def test_extreme_requires_main_clear(self):
        self.assertFalse(is_unlocked("s3x", []))
        self.assertTrue(is_unlocked("s3x", ["s3"]))

    # ---- BOSS 关 ----
    def test_boss_stages_contain_boss(self):
        for bid in ["b1", "b2", "b3"]:
            st = self.stages[bid]
            self.assertEqual(st.type, "boss")
            wave0 = build_wave(st, 0)
            self.assertTrue(all(e.is_boss for e in wave0), f"{bid} 第 1 波应全为 BOSS")

    def test_boss_stats_stronger_than_mobs(self):
        boss = self.enemies["boss_huaxiong"]
        mob = self.enemies["skeleton_soldier"]
        self.assertGreater(boss["hp"], mob["hp"])
        self.assertGreater(boss["attack"], mob["attack"])
        self.assertGreater(boss["exp"], mob["exp"])


if __name__ == "__main__":
    unittest.main()