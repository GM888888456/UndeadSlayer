"""特技（技能）系统：数据驱动定义 + 效果结算。

原版拥有 20+ 特技（如“跳跃吸血”“连斩特技”等）；本原型实现 22 个，
全部定义在 data/skills.json，代码只实现效果结算逻辑（resolve）。

效果字段（均可选，缺省见 SkillDef 默认值）：
- mult / hits / target / lifesteal : 攻击部分（倍率、段数、单体/全体、吸血比例）
- heal_pct                         : 按最大 HP 百分比治疗
- atk_add / atk_ticks              : 自身攻击 buff
- def_add / def_ticks              : 自身防御 buff
- enemy_def_down / _ticks          : 目标破防（降低防御）
- stun_ticks                       : 眩晕目标（跳过其行动）
- energy_restore                   : 自身能量回复
- energy / cooldown                : 能量消耗 / 冷却（tick 数）
- unlock_level                     : 解锁等级（升级时自动解锁，见 sync_unlocked_skills）

resolve() 对 battle 采用鸭子类型约定（避免与 combat 循环依赖）：
player / alive_enemies() / frontmost() / strike() / heal_player() /
add_buff() / cooldowns / log_line()。
"""
from __future__ import annotations

import json
from dataclasses import dataclass
from functools import lru_cache
from typing import Tuple

from .config import DATA_DIR


@dataclass
class SkillDef:
    id: str
    name: str
    kind: str = "attack"          # attack / heal / buff / utility（仅展示用）
    desc: str = ""
    mult: float = 0.0             # 攻击倍率（0 = 无攻击部分）
    hits: int = 1                 # 攻击段数（连斩）
    target: str = "single"        # single / all
    lifesteal: float = 0.0        # 吸血比例（0.5 = 伤害的 50% 回血）
    heal_pct: float = 0.0         # 治疗 = 最大HP * heal_pct
    atk_add: int = 0
    atk_ticks: int = 0
    def_add: int = 0
    def_ticks: int = 0
    enemy_def_down: int = 0       # 目标防御降低值（破防）
    enemy_def_down_ticks: int = 0
    stun_ticks: int = 0           # 眩晕目标 tick 数
    energy_restore: int = 0       # 使用后立即回复的能量
    energy: int = 0               # 释放消耗
    cooldown: int = 0             # 冷却 tick 数
    unlock_level: int = 1         # 解锁等级


@lru_cache(maxsize=1)
def load_skills() -> dict:
    """加载 data/skills.json -> {id: SkillDef}。"""
    path = DATA_DIR / "skills.json"
    raw = json.loads(path.read_text(encoding="utf-8"))
    fields = set(SkillDef.__dataclass_fields__)
    skills = {}
    for entry in raw["skills"]:
        kwargs = {k: v for k, v in entry.items() if k in fields}
        skill = SkillDef(**kwargs)
        if not skill.id or not skill.name:
            raise ValueError(f"技能数据缺少 id/name: {entry!r}")
        skills[skill.id] = skill
    return skills


def get_skill(skill_id: str) -> SkillDef:
    return load_skills()[skill_id]


def unlocked_skills_for_level(level: int) -> list:
    """等级 <= level 时自动解锁的全部特技 ID（按解锁等级、ID 排序）。"""
    skills = sorted(load_skills().values(), key=lambda s: (s.unlock_level, s.id))
    return [s.id for s in skills if s.unlock_level <= level]


def sync_unlocked_skills(player) -> list:
    """把玩家当前等级已解锁的特技补进 player.skills，返回新增的 ID 列表。"""
    newly = []
    for sid in unlocked_skills_for_level(player.level):
        if sid not in player.skills:
            player.skills.append(sid)
            newly.append(sid)
    return newly


def can_use(player, skill: SkillDef, cooldowns: dict) -> Tuple[bool, str]:
    """检查特技是否可用：已解锁 / 冷却结束 / 能量足够。"""
    if skill.id not in player.skills:
        return False, "未解锁该特技"
    cd = cooldowns.get(skill.id, 0)
    if cd > 0:
        return False, f"冷却剩余 {cd} tick"
    if player.energy < skill.energy:
        return False, f"能量不足（需 {skill.energy}，当前 {player.energy}）"
    return True, ""


def resolve(battle, skill: SkillDef) -> dict:
    """结算一次特技释放：扣能量、置冷却、施加全部效果，返回摘要。"""
    player = battle.player
    player.energy -= skill.energy
    if skill.cooldown > 0:
        battle.cooldowns[skill.id] = skill.cooldown
    battle.log_line(f"[特技] {player.name} 施展「{skill.name}」（{skill.desc}）")

    summary = {"damage": 0, "heal": 0, "hits": 0, "energy": 0}

    # ---- 攻击部分（支持多段连击；单体会在目标死亡后顺延到下一个目标）----
    if skill.mult > 0:
        for _ in range(max(1, skill.hits)):
            if skill.target == "all":
                targets = battle.alive_enemies()
            else:
                front = battle.frontmost()
                targets = [front] if front else []
            if not targets:
                break
            for target in targets:
                dealt = battle.strike(target, mult=skill.mult, lifesteal=skill.lifesteal)
                summary["damage"] += dealt
                summary["hits"] += 1
                if skill.enemy_def_down > 0:
                    target.def_down = max(target.def_down, skill.enemy_def_down)
                    target.def_down_ticks = max(target.def_down_ticks, skill.enemy_def_down_ticks)
                if skill.stun_ticks > 0 and target.alive:
                    target.stun_ticks = max(target.stun_ticks, skill.stun_ticks)

    # ---- 治疗 ----
    if skill.heal_pct > 0:
        amount = int(player.total_max_hp * skill.heal_pct)
        summary["heal"] += battle.heal_player(amount)

    # ---- 自身 buff ----
    if skill.atk_add > 0:
        battle.add_buff("attack", skill.atk_add, skill.atk_ticks)
    if skill.def_add > 0:
        battle.add_buff("defense", skill.def_add, skill.def_ticks)

    # ---- 能量回复 ----
    if skill.energy_restore > 0:
        gained = min(skill.energy_restore, player.max_energy - player.energy)
        player.energy += gained
        summary["energy"] = gained

    return summary