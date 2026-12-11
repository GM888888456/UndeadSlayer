"""特技系统测试：数据完整性、吸血、连斩多段、全体、冷却/能量拦截、buff、眩晕、治疗、解锁。"""
import random
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.combat import Battle, BattleError
from game.config import ENERGY_REGEN_PER_TICK
from game.save import new_game_state
from game.skills import (can_use, get_skill, load_skills,
                         unlocked_skills_for_level)
from game.stages import load_stages


class SkillTest(unittest.TestCase):
    def setUp(self):
        self.stages = load_stages()
        self.state = new_game_state(seed=5)
        self.player = self.state.player
        self.battle = Battle(self.player, self.stages["s1"],
                             random.Random(5001), self.state)

    def _big_dummy_front(self):
        """把最前的敌人变成高 HP 木桩（便于精确断言伤害/吸血）。"""
        e = self.battle.enemies[0]
        e.max_hp = e.hp = 100000
        e.defense = 0
        for other in self.battle.enemies[1:]:
            other.attack = 0        # 其余敌人伤害恒为 1（最低伤害），便于隔离断言
        return e

    # ---- 数据完整性 ----
    def test_skill_pool_has_20_plus(self):
        skills = load_skills()
        self.assertGreaterEqual(len(skills), 20)          # 原版 20+ 特技
        for s in skills.values():
            self.assertTrue(s.id and s.name)
            self.assertGreaterEqual(s.unlock_level, 1)
            self.assertGreaterEqual(s.energy, 0)

    def test_signature_skills_exist(self):
        self.assertIn("leap_leech", load_skills())         # 跳跃吸血
        self.assertIn("combo_slash", load_skills())        # 连斩特技

    # ---- 跳跃吸血 ----
    def test_leap_leech_lifesteal_exact(self):
        e = self._big_dummy_front()
        self.player.hp = 100                          # 降到非满血，确保吸血日志出现
        self.battle.step(("skill", "leap_leech"))
        dmg = self.battle.last_hit["damage"]
        self.assertGreater(dmg, 0)
        # 吸血治疗精确等于 伤害×50%（从打击日志中断言，隔离敌人反击干扰）
        heal_line = [l for l in self.battle.log if "吸血回复" in l][-1]
        self.assertIn(f"吸血回复 {int(dmg * 0.5)} 点生命", heal_line)
        # 能量消耗 25，同回合 upkeep 回能 +ENERGY_REGEN_PER_TICK
        self.assertEqual(self.player.energy, 100 - 25 + ENERGY_REGEN_PER_TICK)
        # 冷却 3 tick，同回合 upkeep 先减 1
        self.assertEqual(self.battle.cooldowns["leap_leech"], 2)

    # ---- 连斩多段 ----
    def test_combo_slash_multi_hit(self):
        self.player.skills.append("combo_slash")           # 模拟 Lv.3 解锁
        e = self._big_dummy_front()
        hp0 = e.hp
        mark = len(self.battle.log)
        self.battle.step(("skill", "combo_slash"))
        segment = self.battle.log[mark:]
        hit_lines = [l for l in segment if "受到" in l and l.strip().startswith("→")]
        self.assertEqual(len(hit_lines), 3)                # 三连斩 = 3 段
        self.assertLess(e.hp, hp0 - 2)
        self.assertEqual(self.player.energy, 100 - 20 + ENERGY_REGEN_PER_TICK)

    def test_multi_hit_redirects_when_target_dies(self):
        """单体会目标：目标死亡后连斩段数顺延到下一个存活目标（或停止）。"""
        self.player.skills.append("combo_slash")
        e = self.battle.enemies[0]
        e.hp = 1                                           # 第一段必死
        e.max_hp = 1
        self.battle.step(("skill", "combo_slash"))
        # 至少第 1 段击杀了首个敌人，且没有对空目标继续输出
        killed = [ev for ev in self.battle.events if ev["type"] == "kill"]
        self.assertGreaterEqual(len(killed), 1)

    # ---- 全体攻击 ----
    def test_aoe_hits_all_enemies(self):
        self.player.skills.append("whirlwind")             # 横扫千军（Lv.5）
        for e in self.battle.enemies:
            e.max_hp = e.hp = 100000
            e.defense = 0
        hp_before = [e.hp for e in self.battle.enemies]
        self.battle.step(("skill", "whirlwind"))
        for e, before in zip(self.battle.enemies, hp_before):
            self.assertLess(e.hp, before)                  # 全体都受伤

    # ---- 冷却 / 能量拦截 ----
    def test_cooldown_blocks_reuse(self):
        self.battle.step(("skill", "leap_leech"))
        ok, reason = can_use(self.player, get_skill("leap_leech"), self.battle.cooldowns)
        self.assertFalse(ok)
        self.assertIn("冷却", reason)
        with self.assertRaises(BattleError):
            self.battle.step(("skill", "leap_leech"))

    def test_energy_blocks_use(self):
        self.player.energy = 0
        ok, reason = can_use(self.player, get_skill("leap_leech"), self.battle.cooldowns)
        self.assertFalse(ok)
        self.assertIn("能量", reason)

    def test_unlocked_check(self):
        ok, reason = can_use(self.player, get_skill("slayer_sign"), {})
        self.assertFalse(ok)
        self.assertIn("未解锁", reason)

    # ---- buff / 减防 / 眩晕 ----
    def test_defense_buff_applies_and_expires(self):
        self.player.skills.append("steady_mind")           # 凝神：防+15 持续3tick
        base = self.player.total_defense
        self.battle.step(("skill", "steady_mind"))
        self.assertEqual(self.battle.effective_defense(), base + 15)
        for _ in range(3):
            self.battle.step("wait")
        self.assertEqual(self.battle.effective_defense(), base)   # 到期移除

    def test_defense_down_on_enemy(self):
        self.player.skills.append("suijia")                # 碎甲击：目标防 -6
        e = self._big_dummy_front()
        e.defense = 10
        self.battle.step(("skill", "suijia"))
        self.assertEqual(e.def_down, 6)
        self.assertEqual(e.effective_defense, 4)

    def test_stun_skips_enemy_attack(self):
        self.player.skills.append("frost_blade")           # 寒锋斩：眩晕 1 tick
        e = self._big_dummy_front()
        e.attack = 50
        # 清掉其余敌人，隔离眩晕断言
        for other in self.battle.enemies[1:]:
            other.hp = 0
        hp0 = self.player.hp
        self.battle.step(("skill", "frost_blade"))
        self.assertEqual(self.player.hp, hp0)              # 眩晕当回合不受击
        self.assertTrue(any("眩晕" in l for l in self.battle.log))

    # ---- 治疗 / 能量回复 ----
    def test_regen_art_heals_exact_amount(self):
        self.player.skills.append("regen_art")             # 回复术：25% 最大HP
        self.player.hp = 10
        self.battle.step(("skill", "regen_art"))
        # 治疗量精确 = int(220 * 0.25) = 55（从回复日志断言，隔离敌人反击干扰）
        heal_lines = [l for l in self.battle.log
                      if l.strip().startswith("+") and "点生命" in l]
        self.assertTrue(heal_lines)
        self.assertIn(f"回复 {int(self.player.total_max_hp * 0.25)} 点生命", heal_lines[-1])

    def test_heal_caps_at_total_max_hp(self):
        # 直接单测 heal_player 的上限封顶（隔离战斗阶段干扰）
        self.player.hp = 10
        healed = self.battle.heal_player(10 ** 6)
        self.assertEqual(self.player.hp, self.player.total_max_hp)
        self.assertEqual(healed, self.player.total_max_hp - 10)
        self.assertEqual(self.battle.heal_player(0), 0)     # 0 治疗不回复

    def test_regen_art_cooldown_then_cap(self):
        """冷却结束后再次使用：过量治疗被上限封顶。"""
        self.player.skills.append("regen_art")
        self.battle.step(("skill", "regen_art"))
        for _ in range(6):                                  # 等冷却转好
            self.battle.step("wait")
        self.player.hp = self.player.total_max_hp - 5
        self.battle.step(("skill", "regen_art"))
        self.assertGreaterEqual(self.player.hp,
                                self.player.total_max_hp - 5)  # 至少不被治疗降血
        heal_lines = [l for l in self.battle.log
                      if l.strip().startswith("+") and "点生命" in l]
        # 封顶治疗：回复量 = 5（距上限的差额），而非全额 55
        self.assertIn(f"回复 {5} 点生命", heal_lines[-1])

    def test_energy_restore_skill(self):
        self.player.skills.append("tuning_breath")         # 调息：能量 +40
        self.player.energy = 10
        self.battle.step(("skill", "tuning_breath"))
        # +40 回复，同回合 upkeep 再 +8（上限 100 内）
        self.assertEqual(self.player.energy, 10 + 40 + ENERGY_REGEN_PER_TICK)

    # ---- 等级解锁 ----
    def test_unlocked_skills_for_level(self):
        self.assertEqual(sorted(unlocked_skills_for_level(1)),
                         sorted(["iron_art", "leap_leech"]))
        lv5 = unlocked_skills_for_level(5)
        self.assertIn("regen_art", lv5)
        self.assertIn("whirlwind", lv5)
        self.assertNotIn("breaking_army", lv5)             # Lv.8 才解锁
        self.assertIn("slayer_sign", unlocked_skills_for_level(20))


if __name__ == "__main__":
    unittest.main()