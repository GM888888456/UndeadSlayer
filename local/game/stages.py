"""关卡系统：主线 / BOSS / 副本 / 极限模式，波次配置与解锁链。

- 主线关卡通关后解锁下一关（unlock 字段声明前置关卡）；
- 极限模式（extreme）需先通关对应主线关，敌人按 multiplier 强化、奖励翻倍；
- 副本（dungeon）为可重复刷材料的特殊关卡；
- 敌人模板来自 data/enemies.json，波次生成见 build_wave()。
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from functools import lru_cache
from typing import Optional

from .config import DATA_DIR
from .models import Enemy


@dataclass
class StageDef:
    id: str
    name: str
    type: str = "main"                     # main / boss / dungeon / extreme
    waves: list = field(default_factory=list)   # [[{"enemy": id, "count": n}, ...], ...]
    unlock: Optional[str] = None           # 需先通关的关卡 ID；None = 初始可用
    rewards: dict = field(default_factory=dict)  # {"gold": int, "exp": int}
    multiplier: dict = field(default_factory=dict)  # 极限模式倍率 {hp,atk,def,reward}
    desc: str = ""

    @classmethod
    def from_dict(cls, d: dict) -> "StageDef":
        return cls(
            id=d["id"],
            name=d["name"],
            type=d.get("type", "main"),
            waves=d.get("waves", []),
            unlock=d.get("unlock"),
            rewards=d.get("rewards", {}),
            multiplier=d.get("multiplier", {}),
            desc=d.get("desc", ""),
        )


@lru_cache(maxsize=1)
def load_stages() -> dict:
    """加载 data/stages.json -> {id: StageDef}。"""
    raw = json.loads((DATA_DIR / "stages.json").read_text(encoding="utf-8"))
    return {d["id"]: StageDef.from_dict(d) for d in raw["stages"]}


@lru_cache(maxsize=1)
def load_enemies() -> dict:
    """加载 data/enemies.json -> {id: 模板 dict}。"""
    raw = json.loads((DATA_DIR / "enemies.json").read_text(encoding="utf-8"))
    return {d["id"]: d for d in raw["enemies"]}


def build_wave(stage: StageDef, wave_index: int) -> list:
    """按关卡配置生成某一波的敌人实例（应用极限模式倍率，取整）。"""
    db = load_enemies()
    mult = stage.multiplier or {}
    hp_m = mult.get("hp", 1.0)
    atk_m = mult.get("atk", 1.0)
    def_m = mult.get("def", 1.0)
    reward_m = mult.get("reward", 1.0)
    result = []
    for group in stage.waves[wave_index]:
        tpl = db[group["enemy"]]
        for _ in range(int(group.get("count", 1))):
            hp = int(tpl["hp"] * hp_m)
            result.append(Enemy(
                enemy_id=tpl["id"],
                name=tpl["name"],
                max_hp=hp,
                hp=hp,
                attack=int(tpl["attack"] * atk_m),
                defense=int(tpl["defense"] * def_m),
                exp_reward=int(tpl["exp"] * reward_m),
                gold_reward=int(tpl["gold"] * reward_m),
                drops=list(tpl.get("drops", [])),
                is_boss=bool(tpl.get("is_boss", False)),
            ))
    return result


def is_unlocked(stage_id: str, cleared) -> bool:
    """关卡是否解锁：cleared 为已通关卡 ID 的列表/集合。"""
    st = load_stages()[stage_id]
    return st.unlock is None or st.unlock in cleared


def available_stages(cleared) -> list:
    """当前已解锁的全部关卡（StageDef 列表）。"""
    stages = load_stages()
    return [st for st in stages.values() if is_unlocked(st.id, cleared)]


def validate_all() -> list:
    """自检：波次引用、敌人模板、解锁链完整性。返回错误列表（空 = 通过）。"""
    stages = load_stages()
    enemies = load_enemies()
    errors = []
    for st in stages.values():
        if st.unlock is not None and st.unlock not in stages:
            errors.append(f"{st.id}: unlock 指向不存在的关卡 {st.unlock}")
        if not st.waves:
            errors.append(f"{st.id}: 没有配置波次")
        for wi, wave in enumerate(st.waves):
            if not wave:
                errors.append(f"{st.id} 第 {wi} 波: 空波次")
            for group in wave:
                if group.get("enemy") not in enemies:
                    errors.append(f"{st.id} 第 {wi} 波: 敌人模板 {group.get('enemy')!r} 不存在")
    return errors