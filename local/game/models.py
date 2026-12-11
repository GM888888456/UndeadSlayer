"""核心数据模型：角色（夏侯惇）、敌人、装备、游戏状态。

设计要点：
- Player/Enemy 为可变 dataclass，便于 tick 制战斗结算；
- 装备（Equip）的 equip_id 在打造时按“同配方第几件”生成，保证确定性（不用 uuid/随机数）；
- GameState 是存档持久化的唯一对象（见 save.py）。
"""
from __future__ import annotations

import random
from dataclasses import dataclass, field
from typing import Iterator, Optional

from .config import ENHANCE_STAT_GROWTH, SLOT_ORDER


# ---------------------------------------------------------------- 装备
@dataclass
class Equip:
    """一件装备实例。base_* 为基础值，实际属性随强化等级成长。"""

    equip_id: str                 # 唯一 ID（打造时生成，稳定、可存档）
    recipe_id: str                # 对应 data/equipment.json 中的配方
    name: str
    slot: str                     # weapon / armor / trinket
    rarity: str = "common"
    base_attack: int = 0
    base_defense: int = 0
    base_hp: int = 0
    level: int = 0                # 强化等级（0 = 未强化）

    def _scaled(self, base: int) -> int:
        return int(base * (1 + ENHANCE_STAT_GROWTH * self.level))

    def attack(self) -> int:
        return self._scaled(self.base_attack)

    def defense(self) -> int:
        return self._scaled(self.base_defense)

    def hp(self) -> int:
        return self._scaled(self.base_hp)


# ---------------------------------------------------------------- 角色
@dataclass
class Player:
    """夏侯惇。基础属性随等级成长；总属性 = 基础 + 装备加成。"""

    name: str = "夏侯惇"
    level: int = 1
    exp: int = 0
    hp: int = 220
    max_hp: int = 220
    attack: int = 32              # 基础攻击（不含装备）
    defense: int = 12             # 基础防御（不含装备）
    energy: int = 100
    max_energy: int = 100
    gold: int = 0
    materials: dict = field(default_factory=dict)     # 打造/强化材料
    skills: list = field(default_factory=list)        # 已解锁特技 ID
    inventory: list = field(default_factory=list)     # 拥有装备 [Equip]
    equipped: dict = field(default_factory=dict)      # slot -> equip_id

    # ---- 装备汇总 ----
    def equipped_items(self) -> Iterator[Equip]:
        for slot in SLOT_ORDER:
            eid = self.equipped.get(slot)
            if eid is not None:
                item = self.find_equip(eid)
                if item is not None:
                    yield item

    def find_equip(self, equip_id: str) -> Optional[Equip]:
        for item in self.inventory:
            if item.equip_id == equip_id:
                return item
        return None

    @property
    def gear_attack(self) -> int:
        return sum(i.attack() for i in self.equipped_items())

    @property
    def gear_defense(self) -> int:
        return sum(i.defense() for i in self.equipped_items())

    @property
    def gear_hp(self) -> int:
        return sum(i.hp() for i in self.equipped_items())

    @property
    def total_attack(self) -> int:
        return self.attack + self.gear_attack

    @property
    def total_defense(self) -> int:
        return self.defense + self.gear_defense

    @property
    def total_max_hp(self) -> int:
        return self.max_hp + self.gear_hp

    def clamp_hp(self) -> None:
        """装备/等级变化后，把当前 HP 夹到上限内。"""
        self.hp = max(0, min(self.hp, self.total_max_hp))

    # ---- 资源 ----
    def add_material(self, material: str, count: int = 1) -> None:
        self.materials[material] = self.materials.get(material, 0) + count

    def has_cost(self, cost: dict) -> bool:
        """cost 格式: {"gold": int, "materials": {材料名: 数量}}"""
        if self.gold < cost.get("gold", 0):
            return False
        for name, need in cost.get("materials", {}).items():
            if self.materials.get(name, 0) < need:
                return False
        return True

    def pay_cost(self, cost: dict) -> None:
        self.gold -= cost.get("gold", 0)
        for name, need in cost.get("materials", {}).items():
            self.materials[name] = self.materials.get(name, 0) - need
            if self.materials[name] <= 0:
                del self.materials[name]


# ---------------------------------------------------------------- 敌人
@dataclass
class Enemy:
    """亡灵武将 / 小怪 / BOSS。每次出场生成一个实例。"""

    enemy_id: str
    name: str
    max_hp: int
    hp: int
    attack: int
    defense: int
    exp_reward: int = 0
    gold_reward: int = 0
    drops: list = field(default_factory=list)   # [{"material","chance","count"}]
    is_boss: bool = False
    stun_ticks: int = 0          # 剩余被眩晕 tick 数（特技效果）
    def_down: int = 0            # 被破防降低的防御值
    def_down_ticks: int = 0      # 破防剩余 tick 数

    @property
    def alive(self) -> bool:
        return self.hp > 0

    @property
    def effective_defense(self) -> int:
        return max(0, self.defense - self.def_down)


# ---------------------------------------------------------------- 游戏状态（存档对象）
@dataclass
class GameState:
    """持久化到存档的全部内容：角色 + 进度 + 元数据。"""

    player: Player
    seed: int
    cleared_stages: list = field(default_factory=list)  # 已通关卡 ID（不重复）
    battle_seq: int = 0          # 战斗序号：与 seed 共同决定每场战斗的 rng
    stats: dict = field(default_factory=lambda: {"wins": 0, "losses": 0})
    created_at: str = ""
    updated_at: str = ""

    def has_cleared(self, stage_id: str) -> bool:
        return stage_id in self.cleared_stages

    def mark_cleared(self, stage_id: str) -> bool:
        """标记通关；首次通关返回 True。"""
        if stage_id in self.cleared_stages:
            return False
        self.cleared_stages.append(stage_id)
        return True

    def make_battle_rng(self) -> random.Random:
        """为下一场战斗生成确定性 rng。

        种子 = seed * 1000003 + battle_seq（纯整数合成，跨 Python 版本稳定，
        避免元组种子的哈希弃用告警）；seed 与 battle_seq 均持久化，
        因此读档后的战斗序列依然可复现。
        """
        self.battle_seq += 1
        return random.Random(self.seed * 1000003 + self.battle_seq)