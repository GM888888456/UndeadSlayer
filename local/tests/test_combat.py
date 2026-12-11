"""战斗结算测试：确定性、伤害公式、击杀奖励、波次推进、胜负、能量/冷却、升级。"""
import random
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.combat import Battle, BattleError, compute_damage
from game.config import (ENERGY_REGEN_PER_TICK, LEVEL_UP_GROWTH,
                         WAIT_ENERGY_RESTORE, exp_to_next)
from game.save import new_game_state
from game.stages import load_stages


class CombatTest(unittest.TestCase):
    def setUp(self):
        self.stages = load_stages()

    def _battle(self, seed=7, stage_id="s1", state=None):
        state = state if state is not None else new_game_state(seed=seed)
        rng = random.Random(seed * 1000 + 1)
        return Battle(state.player, self.stages[stage_id], rng, state), state

    # ---- 确定性 ----
    def test_same_seed_same_outcome(self):
        b1, s1 = self._battle(seed=7)
        b2, s2 = self._battle(seed=7)
        self.assertEqual(b1.run(), "won")
        self.assertEqual(b2.run(), "won")
        self.assertEqual(b1.tick, b2.tick)
        self.assertEqual(b1.log, b2.log)          # 完整日志逐行一致
        self.assertEqual(s1.player.hp, s2.player.hp)
        self.assertEqual(s1.player.gold, s2.player.gold)
        self.assertEqual(s1.player.materials, s2.player.materials)

    def test_different_seed_changes_rng_stream(self):
        a = random.Random(1001)
        b = random.Random(2001)
        self.assertNotEqual([a.random() for _ in range(5)],
                            [b.random() for _ in range(5)])

    # ---- 伤害公式 ----
    def test_compute_damage_formula(self):
        rng = random.Random(1)
        self.assertEqual(compute_damage(100, 10, rng, variance=0.0), 90)
        self.assertEqual(compute_damage(5, 100, rng), 1)   # 最低 1 点

    # ---- 波次与胜负 ----
    def test_first_wave_spawned(self):
        b, _ = self._battle()
        self.assertEqual(len(b.alive_enemies()), 3)        # s1 第 1 波 = 3 骷髅兵
        self.assertEqual(b.wave_index, 0)

    def test_wave_progression_and_win(self):
        b, st = self._battle()
        for e in b.enemies[:3]:                          # 第 1 波设为一击必杀
            e.hp = 1
        for _ in range(3):
            b.step("attack")
        self.assertEqual(b.wave_index, 1)                  # 进入第 2 波
        self.assertEqual(len(b.alive_enemies()), 4)        # 2 骷髅 + 2 僵尸
        self.assertEqual(b.run(), "won")
        self.assertIn("s1", st.cleared_stages)
        self.assertEqual(st.stats["wins"], 1)

    def test_player_death_is_lost(self):
        b, st = self._battle()
        st.player.hp = 1
        for e in b.enemies:
            e.attack = 999
        b.step("wait")
        self.assertEqual(b.status, "lost")
        self.assertEqual(st.stats["losses"], 1)

    def test_step_after_finish_raises(self):
        st2 = new_game_state(seed=7)
        b2 = Battle(st2.player, self.stages["fb_ancient_battle"],
                    random.Random(7002), st2)
        b2.run()
        self.assertEqual(b2.status, "won")
        with self.assertRaises(BattleError):
            b2.step("attack")

    # ---- 击杀奖励 ----
    def test_kill_grants_gold_and_exp(self):
        b, st = self._battle()
        enemy = b.alive_enemies()[0]
        enemy.hp = 1                                      # 一击必杀
        gold0, exp0 = st.player.gold, st.player.exp
        b.step("attack")
        self.assertFalse(enemy.alive)
        self.assertEqual(st.player.gold, gold0 + enemy.gold_reward)
        self.assertGreaterEqual(st.player.exp, exp0 + enemy.exp_reward)

    def test_drop_material_granted(self):
        b, st = self._battle()
        enemy = b.alive_enemies()[0]
        enemy.hp = 1
        enemy.drops = [{"material": "soul_essence", "chance": 1.0, "count": 2}]
        b.step("attack")
        self.assertEqual(st.player.materials.get("soul_essence"), 2)

    def test_stage_reward_on_win(self):
        _, st = self._battle(stage_id="fb_ancient_battle")
        st.player.gold = 0
        b = Battle(st.player, self.stages["fb_ancient_battle"],
                   random.Random(7003), st)
        b.run()
        self.assertEqual(b.status, "won")
        self.assertGreaterEqual(st.player.gold, self.stages["fb_ancient_battle"].rewards["gold"])
        self.assertIn("fb_ancient_battle", st.cleared_stages)

    # ---- 能量与冷却 ----
    def test_wait_regen_energy(self):
        b, st = self._battle()
        st.player.energy = 0
        b.step("wait")
        # 调息 +15，回合维护再 +8（上限内）
        self.assertEqual(st.player.energy, WAIT_ENERGY_RESTORE + ENERGY_REGEN_PER_TICK)

    def test_cooldown_ticks_down_each_tick(self):
        b, st = self._battle()
        b.step(("skill", "leap_leech"))                   # Lv.1 自带；冷却 3，同回合 upkeep 减 1
        self.assertEqual(b.cooldowns["leap_leech"], 2)
        b.step("wait")
        self.assertEqual(b.cooldowns["leap_leech"], 1)
        b.step("wait")
        self.assertEqual(b.cooldowns["leap_leech"], 0)
        b.step("wait")
        self.assertEqual(b.cooldowns["leap_leech"], 0)    # 不会减成负数

    def test_invalid_skill_action_raises(self):
        b, st = self._battle()
        st.player.energy = 0
        with self.assertRaises(BattleError):              # 能量不足
            b.step(("skill", "leap_leech"))

    # ---- 升级成长 ----
    def test_level_up_growth_and_full_heal(self):
        b, st = self._battle()
        p = st.player
        p.hp = 10
        p.exp = 0
        p.level = 1
        b.gain_exp(exp_to_next(1))
        self.assertEqual(p.level, 2)
        self.assertEqual(p.max_hp, 220 + LEVEL_UP_GROWTH["max_hp"])
        self.assertEqual(p.attack, 32 + LEVEL_UP_GROWTH["attack"])
        self.assertEqual(p.defense, 12 + LEVEL_UP_GROWTH["defense"])
        self.assertEqual(p.hp, p.total_max_hp)             # 升级全额回复
        self.assertIn("tuning_breath", p.skills)           # Lv.2 解锁调息

    def test_multi_level_jump(self):
        b, st = self._battle()
        p = st.player
        need = exp_to_next(1) + exp_to_next(2)
        b.gain_exp(need)
        self.assertEqual(p.level, 3)
        self.assertEqual(p.exp, 0)


if __name__ == "__main__":
    unittest.main()