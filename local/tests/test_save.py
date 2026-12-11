"""存档系统测试：新游戏默认值、序列化往返、版本校验、原子写、槽位管理。"""
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from game.config import SAVE_VERSION
from game.equipment import enhance, equip_item, forge
from game.save import (SaveError, SaveNotFound, SaveVersionError, delete_save,
                       load_game, list_saves, new_game_state, save_game)


class SaveTest(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self._tmp.name)

    def tearDown(self):
        self._tmp.cleanup()

    def test_new_game_defaults(self):
        st = new_game_state(seed=1)
        p = st.player
        self.assertEqual(p.name, "夏侯惇")
        self.assertEqual(p.level, 1)
        self.assertEqual(p.max_hp, 220)
        self.assertEqual(p.attack, 32)
        self.assertEqual(p.defense, 12)
        self.assertGreater(p.gold, 0)
        # Lv.1 应解锁初始特技（含“跳跃吸血”）
        self.assertIn("iron_art", p.skills)
        self.assertIn("leap_leech", p.skills)
        self.assertEqual(st.seed, 1)
        self.assertEqual(st.cleared_stages, [])

    def test_roundtrip_preserves_everything(self):
        st = new_game_state(seed=42)
        p = st.player
        p.add_material("iron_ore", 10)
        eq = forge(p, "iron_sword")            # 消耗金币/材料
        equip_item(p, eq)
        enhance(p, eq)                          # 强化 +1
        p.gold = 777
        p.exp = 55
        p.hp = 123
        p.level = 3
        p.max_hp = 260
        p.attack = 42
        p.defense = 18
        st.cleared_stages.extend(["s1", "s2"])
        st.battle_seq = 9
        st.stats["wins"] = 4
        path = save_game(st, "t1", self.dir)
        self.assertTrue(path.exists())
        data = json.loads(path.read_text(encoding="utf-8"))
        self.assertEqual(data["version"], SAVE_VERSION)
        self.assertIn("created_at", data)
        self.assertIn("updated_at", data)

        st2 = load_game("t1", self.dir)
        self.assertEqual(st2.seed, 42)
        self.assertEqual(st2.battle_seq, 9)
        self.assertEqual(st2.stats["wins"], 4)
        self.assertEqual(st2.cleared_stages, ["s1", "s2"])
        self.assertEqual(st2.player.level, 3)
        self.assertEqual(st2.player.gold, 777)
        self.assertEqual(st2.player.exp, 55)
        self.assertEqual(st2.player.hp, 123)
        self.assertEqual(st2.player.max_hp, 260)
        self.assertEqual(st2.player.attack, 42)
        self.assertEqual(st2.player.defense, 18)
        self.assertEqual(st2.player.materials.get("iron_ore"), p.materials["iron_ore"])
        self.assertEqual(st2.player.skills, p.skills)
        # 装备与强化等级、穿戴状态
        eq2 = st2.player.find_equip(eq.equip_id)
        self.assertIsNotNone(eq2)
        self.assertEqual(eq2.level, 1)
        self.assertEqual(eq2.attack(), eq.attack())
        self.assertEqual(st2.player.equipped["weapon"], eq.equip_id)

    def test_overwrite_same_slot_keeps_latest(self):
        st = new_game_state(seed=1)
        st.player.gold = 1
        save_game(st, "x", self.dir)
        st.player.gold = 2
        save_game(st, "x", self.dir)
        self.assertEqual(load_game("x", self.dir).player.gold, 2)

    def test_missing_slot_raises(self):
        with self.assertRaises(SaveNotFound):
            load_game("nope", self.dir)

    def test_unknown_version_raises(self):
        path = self.dir / "save_bad.json"
        path.write_text(json.dumps({"version": 99, "seed": 1, "player": {}}),
                        encoding="utf-8")
        with self.assertRaises(SaveVersionError):
            load_game("bad", self.dir)

    def test_corrupt_json_raises_save_error(self):
        (self.dir / "save_cor.json").write_text("{not valid json", encoding="utf-8")
        with self.assertRaises(SaveError):
            load_game("cor", self.dir)

    def test_missing_field_raises_save_error(self):
        (self.dir / "save_inc.json").write_text(json.dumps({"version": 1}),
                                                encoding="utf-8")
        with self.assertRaises(SaveError):
            load_game("inc", self.dir)

    def test_list_and_delete(self):
        st = new_game_state(seed=1)
        save_game(st, "a", self.dir)
        save_game(st, "b", self.dir)
        slots = {s["slot"] for s in list_saves(self.dir)}
        self.assertEqual(slots, {"a", "b"})
        for s in list_saves(self.dir):
            self.assertEqual(s["version"], SAVE_VERSION)
        self.assertTrue(delete_save("a", self.dir))
        self.assertFalse(delete_save("a", self.dir))
        self.assertEqual({s["slot"] for s in list_saves(self.dir)}, {"b"})

    def test_atomic_write_leaves_no_tmp_files(self):
        st = new_game_state(seed=1)
        save_game(st, "x", self.dir)
        leftovers = list(self.dir.glob(".tmp_*"))
        self.assertEqual(leftovers, [])

    def test_seed_and_battle_seq_persist(self):
        st = new_game_state(seed=777)
        st.make_battle_rng()
        st.make_battle_rng()
        self.assertEqual(st.battle_seq, 2)
        save_game(st, "seq", self.dir)
        st2 = load_game("seq", self.dir)
        self.assertEqual(st2.seed, 777)
        self.assertEqual(st2.battle_seq, 2)
        # 读档后的 rng 序列与原状态一致
        self.assertEqual(st2.make_battle_rng().random(), st.make_battle_rng().random())


if __name__ == "__main__":
    unittest.main()