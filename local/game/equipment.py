"""装备系统：打造（配方驱动）+ 强化（升级）+ 装备/卸下。

- 配方定义在 data/equipment.json（7 件：武器/防具/饰品）；
- 打造消耗金币 + 材料；equip_id 按“同配方第几件”确定性生成；
- 强化消耗金币 + 铁石（iron_ore），每级 +25% 基础属性，最高 +10；
- 穿戴后角色总属性 = 基础 + 装备加成（见 models.Player.total_*）。
"""
from __future__ import annotations

import json
from functools import lru_cache
from typing import Tuple

from .config import (DATA_DIR, ENHANCE_GOLD_BASE, ENHANCE_MATERIAL,
                     ENHANCE_STAT_GROWTH, MAX_ENHANCE_LEVEL, SLOT_ORDER)
from .models import Equip


class EquipmentError(Exception):
    """打造/强化/穿戴失败（资源不足、已达上限、槽位非法等）。"""


@lru_cache(maxsize=1)
def load_recipes() -> dict:
    """加载 data/equipment.json -> {id: 配方 dict}。"""
    raw = json.loads((DATA_DIR / "equipment.json").read_text(encoding="utf-8"))
    return {r["id"]: r for r in raw["recipes"]}


def forge_cost(recipe: dict) -> dict:
    return recipe.get("cost", {"gold": 0, "materials": {}})


def _missing_report(player, cost: dict) -> str:
    missing = []
    if player.gold < cost.get("gold", 0):
        missing.append(f"金币差 {cost['gold'] - player.gold}")
    for name, need in cost.get("materials", {}).items():
        have = player.materials.get(name, 0)
        if have < need:
            missing.append(f"{name} 差 {need - have}")
    return "、".join(missing) if missing else "资源不足"


def can_forge(player, recipe_id: str) -> Tuple[bool, str]:
    recipes = load_recipes()
    if recipe_id not in recipes:
        return False, f"配方不存在: {recipe_id}"
    cost = forge_cost(recipes[recipe_id])
    if not player.has_cost(cost):
        return False, "资源不足：" + _missing_report(player, cost)
    return True, ""


def forge(player, recipe_id: str) -> Equip:
    """消耗资源打造一件装备并放入背包；失败抛 EquipmentError。"""
    recipes = load_recipes()
    ok, reason = can_forge(player, recipe_id)
    if not ok:
        raise EquipmentError(reason)
    recipe = recipes[recipe_id]
    player.pay_cost(forge_cost(recipe))
    seq = sum(1 for it in player.inventory if it.recipe_id == recipe_id) + 1
    base = recipe.get("base", {})
    equip = Equip(
        equip_id=f"{recipe_id}#{seq}",
        recipe_id=recipe_id,
        name=recipe["name"],
        slot=recipe["slot"],
        rarity=recipe.get("rarity", "common"),
        base_attack=int(base.get("attack", 0)),
        base_defense=int(base.get("defense", 0)),
        base_hp=int(base.get("hp", 0)),
    )
    player.inventory.append(equip)
    return equip


def enhance_cost(equip: Equip) -> dict:
    """下一级强化消耗：金币 = 基础值 × (当前等级+1)，材料 = iron_ore × (当前等级+1)。"""
    n = equip.level + 1
    return {"gold": ENHANCE_GOLD_BASE * n, "materials": {ENHANCE_MATERIAL: n}}


def can_enhance(player, equip: Equip) -> Tuple[bool, str]:
    if equip.level >= MAX_ENHANCE_LEVEL:
        return False, f"已达最高强化等级 +{MAX_ENHANCE_LEVEL}"
    cost = enhance_cost(equip)
    if not player.has_cost(cost):
        return False, "资源不足：" + _missing_report(player, cost)
    return True, ""


def enhance(player, equip: Equip) -> Equip:
    """强化一级（基础属性 +25%/级）；失败抛 EquipmentError。"""
    ok, reason = can_enhance(player, equip)
    if not ok:
        raise EquipmentError(reason)
    player.pay_cost(enhance_cost(equip))
    equip.level += 1
    return equip


def equip_item(player, equip: Equip) -> None:
    """穿戴装备（替换同槽位已有装备），并把 HP 夹到新上限内。"""
    if equip.slot not in SLOT_ORDER:
        raise EquipmentError(f"未知槽位: {equip.slot}")
    if not any(it.equip_id == equip.equip_id for it in player.inventory):
        raise EquipmentError("装备不在背包中")
    player.equipped[equip.slot] = equip.equip_id
    player.clamp_hp()


def unequip(player, slot: str) -> None:
    if slot in player.equipped:
        del player.equipped[slot]
        player.clamp_hp()


def gear_summary(player) -> dict:
    """当前装备的总属性加成（展示/测试用）。"""
    return {"attack": player.gear_attack, "defense": player.gear_defense,
            "hp": player.gear_hp}