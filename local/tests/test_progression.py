"""进度/成长集成测试：经验曲线、升级解锁、存档-读档-续战、run.py 演示端到端回归。"""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.combat import Battle
from game.config import exp_to_next
from game.equipment import equip_item, forge
from game.save import (delete_save, load_game, new_game_state, save_game,
                       SAVES_DIR)
from game.stages import build_wave, load_stages


class ProgressionTest(unittest.TestCase):
    def test_exp_curve_is_monotonic(self):
        self.assertEqual(exp_to_next(1), 80)
        self.assertEqual(exp_to_next(2), 320)
        self.assertGreater(exp_to_next(5), exp_to_next(4))
        self.assertGreater(exp_to_next(10), exp_to_next(9))

    def test_skill_unlock_via_battle_level_up(self):
        state = new_game_state(seed=1)
        p = state.player
        self.assertNotIn("combo_slash", p.skills)           # Lv.3 才解锁
        stages = load_stages()
        b = Battle(p, stages["s1"], state.make_battle_rng(), state)
        b.gain_exp(exp_to_next(1) + exp_to_next(2))         # 直接灌到 Lv.3
        self.assertEqual(p.level, 3)
        self.assertIn("combo_slash", p.skills)

    def test_save_reload_continue_fighting(self):
        """打一场 → 存档 → 读档 → 继续打下一场：进度与 rng 序列都延续。"""
        with tempfile.TemporaryDirectory() as tmp:
            state = new_game_state(seed=99)
            stages = load_stages()
            b1 = Battle(state.player, stages["s1"], state.make_battle_rng(), state)
            self.assertEqual(b1.run(), "won")
            save_game(state, "prog", tmp)

            loaded = load_game("prog", tmp)
            self.assertEqual(loaded.cleared_stages, ["s1"])
            self.assertEqual(loaded.battle_seq, state.battle_seq)
            self.assertEqual(loaded.player.level, state.player.level)
            self.assertEqual(loaded.player.gold, state.player.gold)

            b2 = Battle(loaded.player, stages["s2"], loaded.make_battle_rng(), loaded)
            self.assertEqual(b2.run(), "won")
            self.assertEqual(loaded.cleared_stages, ["s1", "s2"])
            self.assertEqual(loaded.battle_seq, 2)

    def test_replaying_cleared_stage_still_works(self):
        """重复刷已通关卡（肝材料/经验）不报错，且不再重复计入首通。"""
        state = new_game_state(seed=8)
        stages = load_stages()
        b1 = Battle(state.player, stages["fb_ancient_battle"],
                    state.make_battle_rng(), state)
        self.assertEqual(b1.run(), "won")
        self.assertEqual(state.cleared_stages, ["fb_ancient_battle"])
        b2 = Battle(state.player, stages["fb_ancient_battle"],
                    state.make_battle_rng(), state)
        self.assertEqual(b2.run(), "won")
        self.assertEqual(state.cleared_stages, ["fb_ancient_battle"])  # 不重复

    def test_extreme_stage_reward_double(self):
        stages = load_stages()
        normal = build_wave(stages["s1"], 0)
        extreme = build_wave(stages["s1x"], 0)
        self.assertEqual(sum(e.gold_reward for e in extreme),
                         sum(e.gold_reward for e in normal) * 2)
        self.assertEqual(sum(e.exp_reward for e in extreme),
                         sum(e.exp_reward for e in normal) * 2)

    # ---- 端到端：直接跑 run.py 的完整演示（含存档/读档/全关卡）----
    def test_run_demo_end_to_end(self):
        import run as demo
        buf = io.StringIO()
        slot = "test_demo_e2e"
        try:
            with contextlib.redirect_stdout(buf):
                rc = demo.main(["--slot", slot])
            self.assertEqual(rc, 0, f"演示退出码应为 0，实际 {rc}；输出尾部:\n"
                                   + buf.getvalue()[-2000:])
            out = buf.getvalue()
            self.assertIn("新游戏", out)
            self.assertIn("存档", out)
            self.assertIn("读档校验", out)
            self.assertIn("全部 BOSS 关卡通关", out)
            # 演示确实在 saves/ 落过盘
            self.assertTrue((SAVES_DIR / f"save_{slot}.json").exists())
        finally:
            delete_save(slot)


if __name__ == "__main__":
    unittest.main()