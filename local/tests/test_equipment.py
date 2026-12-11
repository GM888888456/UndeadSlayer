"""装备系统测试：配方加载、打造（资源校验/扣除/唯一 ID）、强化（成长/上限）、穿戴属性汇总。"""
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.config import ENHANCE_GOLD_BASE, ENHANCE_STAT_GROWTH, MAX_ENHANCE_LEVEL
from game.equipment import (EquipmentError, can_enhance, can_forge, enhance,
                            enhance_cost, equip_item, forge, load_recipes,
                            unequip)
from game.save import new_game_state


class EquipmentTest(unittest.TestCase):
    def setUp(self):
        self.state = new_game_state(seed=3)
        self.p = self.state.player

    # ---- 配方数据 ----
    def test_recipes_load_with_all_slots(self):
        recipes = load_recipes()
        self.assertGreaterEqual(len(recipes), 5)
        self.assertEqual({r["slot"] for r in recipes.values()},
                         {"weapon", "armor", "trinket"})
        for r in recipes.values():
            self.assertIn("cost", r)
            self.assertIn("base", r)

    # ---- 打造 ----
    def test_forge_blocked_by_missing_resources(self):
        # 初始：金币 200、iron_ore 2 < 3 → 铁剑不可打造
        ok, reason = can_forge(self.p, "iron_sword")
        self.assertFalse(ok)
        self.assertIn("资源不足", reason)
        self.p.add_material("iron_ore", 5)
        ok, _ = can_forge(self.p, "iron_sword")
        self.assertTrue(ok)

    def test_forge_unknown_recipe(self):
        ok, reason = can_forge(self.p, "no_such_recipe")
        self.assertFalse(ok)
        self.assertIn("配方不存在", reason)
        with self.assertRaises(EquipmentError):
            forge(self.p, "no_such_recipe")

    def test_forge_success_consumes_and_creates(self):
        self.p.add_material("iron_ore", 5)
        gold0 = self.p.gold
        eq = forge(self.p, "iron_sword")
        self.assertEqual(eq.attack(), 12)
        self.assertEqual(eq.level, 0)
        self.assertEqual(eq.slot, "weapon")
        self.assertIn(eq, self.p.inventory)
        self.assertEqual(self.p.gold, gold0 - 100)                    # 扣金币
        self.assertEqual(self.p.materials["iron_ore"], 2 + 5 - 3)     # 扣材料
        # 同配方第二件 → 不同 equip_id（确定性编号）
        eq2 = forge(self.p, "iron_sword")
        self.assertNotEqual(eq.equip_id, eq2.equip_id)
        self.assertEqual(len(self.p.inventory), 2)

    # ---- 强化 ----
    def test_enhance_increases_stats(self):
        self.p.add_material("iron_ore", 20)
        eq = forge(self.p, "iron_sword")
        cost = enhance_cost(eq)
        self.assertEqual(cost, {"gold": ENHANCE_GOLD_BASE,
                                "materials": {"iron_ore": 1}})
        ok, _ = can_enhance(self.p, eq)          # 打造后金币 100 ≥ 80，可强化
        self.assertTrue(ok)
        enhance(self.p, eq)
        self.assertEqual(eq.level, 1)
        self.assertEqual(eq.attack(), int(12 * (1 + ENHANCE_STAT_GROWTH)))  # 15
        self.p.gold += ENHANCE_GOLD_BASE * 2     # 补钱验证 +1 → +2 仍可强化
        ok, _ = can_enhance(self.p, eq)
        self.assertTrue(ok)

    def test_enhance_stops_at_max_level(self):
        self.p.add_material("iron_ore", 200)
        self.p.gold = 10 ** 6
        eq = forge(self.p, "iron_sword")
        for _ in range(MAX_ENHANCE_LEVEL):
            enhance(self.p, eq)
        self.assertEqual(eq.level, MAX_ENHANCE_LEVEL)
        ok, reason = can_enhance(self.p, eq)
        self.assertFalse(ok)
        self.assertIn("最高强化等级", reason)
        with self.assertRaises(EquipmentError):
            enhance(self.p, eq)

    def test_enhance_blocked_by_insufficient_gold(self):
        self.p.add_material("iron_ore", 20)
        eq = forge(self.p, "iron_sword")
        self.p.gold = 0
        ok, reason = can_enhance(self.p, eq)
        self.assertFalse(ok)
        self.assertIn("金币", reason)

    # ---- 穿戴与属性汇总 ----
    def test_equip_and_unequip_change_totals(self):
        self.p.add_material("iron_ore", 5)
        eq = forge(self.p, "iron_sword")
        self.assertEqual(self.p.total_attack, 32)          # 基础攻击
        equip_item(self.p, eq)
        self.assertEqual(self.p.total_attack, 32 + 12)
        self.assertEqual(self.p.equipped["weapon"], eq.equip_id)
        unequip(self.p, "weapon")
        self.assertEqual(self.p.total_attack, 32)
        self.assertNotIn("weapon", self.p.equipped)

    def test_equip_replaces_same_slot(self):
        self.p.add_material("iron_ore", 30)
        self.p.add_material("soul_essence", 2)
        self.p.gold = 5000
        iron = forge(self.p, "iron_sword")
        steel = forge(self.p, "steel_sword")
        equip_item(self.p, iron)
        equip_item(self.p, steel)                          # 替换同槽位
        self.assertEqual(self.p.equipped["weapon"], steel.equip_id)
        self.assertEqual(self.p.total_attack, 32 + steel.attack())

    def test_equip_not_in_inventory_raises(self):
        from game.models import Equip
        ghost = Equip(equip_id="ghost#1", recipe_id="iron_sword",
                      name="幻影铁剑", slot="weapon")
        with self.assertRaises(EquipmentError):
            equip_item(self.p, ghost)

    def test_hp_clamped_when_removing_hp_gear(self):
        self.p.add_material("iron_ore", 10)
        self.p.gold = 500
        armor = forge(self.p, "leather_armor")             # 防+8 命+40
        equip_item(self.p, armor)
        self.assertEqual(self.p.total_max_hp, 220 + 40)
        self.p.hp = self.p.total_max_hp                    # 满血
        unequip(self.p, "armor")
        self.assertLessEqual(self.p.hp, 220)               # 卸下后 HP 被夹回上限


if __name__ == "__main__":
    unittest.main()