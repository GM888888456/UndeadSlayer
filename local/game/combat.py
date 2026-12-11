"""Tick/回合制战斗结算。

原版“点触移动 + 靠近敌人自动普攻”映射为本地版的回合结算：
每个 tick = 一个行动轮，玩家选择 {普攻 / 特技 / 调息}，随后所有存活敌人行动。

确定性保证：全部随机数（伤害浮动、掉落）来自注入的 random.Random 实例；
同一 (seed, battle_seq) 必得同一场战斗的完整可复现结果。
"""
from __future__ import annotations

import random
from typing import Callable, Optional

from . import skills as skill_lib
from .config import (DAMAGE_VARIANCE, ENERGY_REGEN_PER_TICK,
                     LEVEL_UP_GROWTH, MAX_TICKS_PER_BATTLE, WAIT_ENERGY_RESTORE,
                     exp_to_next)
from .stages import build_wave


class BattleError(Exception):
    """非法操作：未解锁/冷却中/能量不足的特技、未知动作、对已结束的战斗继续操作。"""


def compute_damage(atk: int, defense: int, rng: random.Random,
                   variance: float = DAMAGE_VARIANCE) -> int:
    """伤害 = 攻击 × (1 ± variance 随机) - 防御，最低 1。给定 rng 则完全确定。"""
    raw = atk * (1.0 + rng.uniform(-variance, variance))
    return max(1, int(raw) - defense)


class Battle:
    """一场关卡战斗：波次推进 → 玩家/敌人交替行动 → 胜负结算。"""

    def __init__(self, player, stage, rng: random.Random, game_state=None):
        self.player = player
        self.stage = stage                # stages.StageDef
        self.rng = rng
        self.game_state = game_state      # 可选：写回胜负统计与关卡进度
        self.status = "running"           # running / won / lost / timeout
        self.tick = 0
        self.wave_index = 0
        self.enemies: list = []
        self.log: list = []               # 完整日志（测试/调试用）
        self.events: list = []            # 结构化事件：wave/kill/drop/level_up/win/lose
        self.cooldowns: dict = {}         # skill_id -> 剩余 tick
        self.player_buffs: list = []      # [{"stat","amount","ticks"}]
        self.last_hit: dict = {}          # 最近一次打击结果（测试断言用）
        self._spawn_wave(0)

    # ---------------------------------------------------------------- 查询
    def alive_enemies(self) -> list:
        return [e for e in self.enemies if e.alive]

    def frontmost(self):
        """最靠前的存活敌人（简化原版的“靠近自动普攻”目标选择）。"""
        alive = self.alive_enemies()
        return alive[0] if alive else None

    def effective_attack(self) -> int:
        bonus = sum(b["amount"] for b in self.player_buffs if b["stat"] == "attack")
        return self.player.total_attack + bonus

    def effective_defense(self) -> int:
        bonus = sum(b["amount"] for b in self.player_buffs if b["stat"] == "defense")
        return self.player.total_defense + bonus

    def log_line(self, text: str) -> None:
        self.log.append(text)

    # ---------------------------------------------------------------- 波次
    def _spawn_wave(self, index: int) -> None:
        self.wave_index = index
        self.enemies = build_wave(self.stage, index)
        names = "、".join(e.name for e in self.enemies)
        if any(e.is_boss for e in self.enemies):
            self.log_line(f"[BOSS] 第 {index + 1} 波：{names} 现身！")
        else:
            self.log_line(f"[波次] 第 {index + 1}/{len(self.stage.waves)} 波：{names} 出现")
        self.events.append({"type": "wave", "wave": index,
                            "enemies": [e.name for e in self.enemies]})

    # ---------------------------------------------------------------- 玩家行动
    def _do_action(self, action) -> None:
        if action == "attack":
            target = self.frontmost()
            if target is None:
                return
            self.log_line(f"[T{self.tick}] {self.player.name} 普攻")
            self.strike(target, mult=1.0)
        elif action == "wait":
            gain = min(WAIT_ENERGY_RESTORE, self.player.max_energy - self.player.energy)
            self.player.energy += gain
            self.log_line(f"[T{self.tick}] {self.player.name} 调息聚气（能量 +{gain}）")
        elif isinstance(action, tuple) and action[0] == "skill":
            try:
                skill = skill_lib.get_skill(action[1])
            except KeyError as exc:
                raise BattleError(f"特技不存在: {action[1]}") from exc
            ok, reason = skill_lib.can_use(self.player, skill, self.cooldowns)
            if not ok:
                raise BattleError(f"无法使用「{skill.name}」: {reason}")
            skill_lib.resolve(self, skill)
        else:
            raise BattleError(f"未知动作: {action!r}")

    def strike(self, enemy, mult: float = 1.0, lifesteal: float = 0.0) -> int:
        """玩家打击一个敌人；吸血按比例回血；击杀则结算奖励。"""
        atk = int(self.effective_attack() * mult)
        dmg = compute_damage(atk, enemy.effective_defense, self.rng)
        enemy.hp = max(0, enemy.hp - dmg)
        line = f"    → {enemy.name} 受到 {dmg} 点伤害（HP {enemy.hp}/{enemy.max_hp}）"
        if lifesteal > 0 and dmg > 0:
            heal = self.heal_player(int(dmg * lifesteal))
            if heal > 0:
                line += f"，{self.player.name} 吸血回复 {heal} 点生命"
        self.log_line(line)
        self.last_hit = {"enemy": enemy.name, "damage": dmg, "hp_left": enemy.hp}
        if enemy.hp <= 0:
            self._on_kill(enemy)
        return dmg

    def heal_player(self, amount: int) -> int:
        if amount <= 0:
            return 0
        before = self.player.hp
        self.player.hp = min(self.player.total_max_hp, self.player.hp + amount)
        healed = self.player.hp - before
        if healed > 0:
            self.log_line(f"    + {self.player.name} 回复 {healed} 点生命"
                          f"（HP {self.player.hp}/{self.player.total_max_hp}）")
        return healed

    def add_buff(self, stat: str, amount: int, ticks: int) -> None:
        self.player_buffs.append({"stat": stat, "amount": amount, "ticks": ticks})
        label = "攻击" if stat == "attack" else "防御"
        self.log_line(f"    ↑ {self.player.name} {label} +{amount}（持续 {ticks} tick）")

    # ---------------------------------------------------------------- 击杀奖励
    def _on_kill(self, enemy) -> None:
        self.log_line(f"    ✗ {enemy.name} 被斩杀！")
        self.events.append({"type": "kill", "enemy": enemy.name, "is_boss": enemy.is_boss})
        self.player.gold += enemy.gold_reward
        self.gain_exp(enemy.exp_reward)
        for drop in enemy.drops:
            if self.rng.random() < drop["chance"]:
                count = drop.get("count", 1)
                self.player.add_material(drop["material"], count)
                self.log_line(f"    ◆ 拾取材料：{drop['material']} ×{count}")
                self.events.append({"type": "drop", "material": drop["material"],
                                    "count": count})

    def gain_exp(self, amount: int) -> None:
        """获得经验并处理连续升级（升级全额回复，按等级自动解锁特技）。"""
        if amount <= 0:
            return
        p = self.player
        p.exp += amount
        self.log_line(f"    经验 +{amount}（当前 {p.exp}）")
        while p.exp >= exp_to_next(p.level):
            p.exp -= exp_to_next(p.level)
            p.level += 1
            p.max_hp += LEVEL_UP_GROWTH["max_hp"]
            p.attack += LEVEL_UP_GROWTH["attack"]
            p.defense += LEVEL_UP_GROWTH["defense"]
            p.max_energy += LEVEL_UP_GROWTH["max_energy"]
            p.hp = p.total_max_hp          # 升级全额回复（原版近似）
            p.energy = p.max_energy
            newly = skill_lib.sync_unlocked_skills(p)
            msg = (f"★ 升级！→ Lv.{p.level}（生命全满；攻 +{LEVEL_UP_GROWTH['attack']} "
                   f"防 +{LEVEL_UP_GROWTH['defense']} 能量上限 +{LEVEL_UP_GROWTH['max_energy']}）")
            if newly:
                names = "、".join(skill_lib.get_skill(s).name for s in newly)
                msg += f"；解锁新特技：{names}"
            self.log_line(msg)
            self.events.append({"type": "level_up", "level": p.level, "new_skills": newly})

    # ---------------------------------------------------------------- 敌人阶段
    def _enemy_phase(self) -> None:
        for enemy in self.alive_enemies():
            if enemy.stun_ticks > 0:
                enemy.stun_ticks -= 1
                self.log_line(f"    {enemy.name} 被眩晕，无法行动")
                continue
            dmg = compute_damage(enemy.attack, self.effective_defense(), self.rng)
            self.player.hp = max(0, self.player.hp - dmg)
            self.log_line(f"    ← {enemy.name} 攻击，{self.player.name} 受到 {dmg} 点伤害"
                          f"（HP {self.player.hp}/{self.player.total_max_hp}）")
            if self.player.hp <= 0:
                self._on_loss()
                return

    # ---------------------------------------------------------------- 回合维护
    def _upkeep(self) -> None:
        for sid, cd in list(self.cooldowns.items()):
            if cd > 0:
                self.cooldowns[sid] = cd - 1
        for buff in list(self.player_buffs):
            buff["ticks"] -= 1
            if buff["ticks"] <= 0:
                self.player_buffs.remove(buff)
        for enemy in self.enemies:
            if enemy.def_down_ticks > 0:
                enemy.def_down_ticks -= 1
                if enemy.def_down_ticks <= 0:
                    enemy.def_down = 0
        self.player.energy = min(self.player.max_energy,
                                 self.player.energy + ENERGY_REGEN_PER_TICK)
        self.tick += 1

    # ---------------------------------------------------------------- 胜负
    def _on_win(self) -> None:
        self.status = "won"
        rewards = self.stage.rewards or {}
        gold = int(rewards.get("gold", 0))
        exp = int(rewards.get("exp", 0))
        self.player.gold += gold
        self.log_line(f"══ 关卡「{self.stage.name}」通关！奖励：金币 +{gold}，经验 +{exp} ══")
        if exp:
            self.gain_exp(exp)
        if self.game_state is not None:
            first = self.game_state.mark_cleared(self.stage.id)
            self.game_state.stats["wins"] = self.game_state.stats.get("wins", 0) + 1
            if first:
                self.log_line(f"（首次通关！进度已记录：{self.stage.id}）")
        self.events.append({"type": "win", "stage": self.stage.id})

    def _on_loss(self) -> None:
        self.status = "lost"
        self.log_line(f"══ {self.player.name} 阵亡……战斗失败 ══")
        if self.game_state is not None:
            self.game_state.stats["losses"] = self.game_state.stats.get("losses", 0) + 1
        self.events.append({"type": "lose", "stage": self.stage.id})

    # ---------------------------------------------------------------- 主循环
    def step(self, action) -> str:
        """推进一个 tick：玩家行动 →（清场则进下一波）→ 敌人行动 → 维护 → 结束检查。"""
        if self.status != "running":
            raise BattleError(f"战斗已结束（{self.status}）")
        had_enemies = bool(self.alive_enemies())
        self._do_action(action)
        if self.status == "running":
            if self.alive_enemies():
                self._enemy_phase()
            elif had_enemies:
                # 玩家行动清场：还有下一波则立即生成（新波敌人当回合行动），否则获胜
                if self.wave_index + 1 < len(self.stage.waves):
                    self._spawn_wave(self.wave_index + 1)
                    self._enemy_phase()
                else:
                    self._on_win()
        if self.status == "running":
            self._upkeep()
            if self.tick >= MAX_TICKS_PER_BATTLE:
                self._on_loss()
                self.log_line("（达到 tick 上限，超时判负）")
        return self.status

    def auto_action(self):
        """简单确定性 AI（演示与自动战斗用）：
        低 HP 先治疗 → 期望伤害最高的可用攻击特技 → 能量枯竭则调息 → 普攻。"""
        p = self.player
        hp_ratio = p.hp / max(1, p.total_max_hp)
        # 1) HP 低于 60% 时优先治疗类特技
        if hp_ratio < 0.6:
            for sid in p.skills:
                sk = skill_lib.get_skill(sid)
                if sk.heal_pct > 0:
                    ok, _ = skill_lib.can_use(p, sk, self.cooldowns)
                    if ok:
                        return ("skill", sid)
        # 2) 攻击特技：按期望收益排序（全体加成、吸血加成），能量低者优先
        candidates = []
        for sid in p.skills:
            sk = skill_lib.get_skill(sid)
            if sk.mult <= 0:
                continue
            ok, _ = skill_lib.can_use(p, sk, self.cooldowns)
            if not ok:
                continue
            expected = sk.mult * max(1, sk.hits)
            if sk.target == "all" and len(self.alive_enemies()) > 1:
                expected *= 1.6
            if sk.lifesteal > 0:
                expected *= 1.2
            candidates.append((expected, -sk.energy, sid))
        if candidates:
            candidates.sort(reverse=True)
            return ("skill", candidates[0][2])
        # 3) 能量不足且无技能可用 → 调息
        if p.energy < ENERGY_REGEN_PER_TICK * 3:
            return "wait"
        return "attack"

    def run(self, max_ticks: Optional[int] = None,
            policy: Optional[Callable[["Battle"], object]] = None) -> str:
        """自动战斗直到结束，返回最终状态（won/lost/timeout）。"""
        limit = max_ticks or MAX_TICKS_PER_BATTLE
        while self.status == "running" and self.tick < limit:
            action = policy(self) if policy else self.auto_action()
            self.step(action)
        if self.status == "running":
            self.status = "timeout"
            if self.game_state is not None:
                self.game_state.stats["losses"] = self.game_state.stats.get("losses", 0) + 1
        return self.status

    def summary(self) -> dict:
        return {
            "stage": self.stage.id,
            "status": self.status,
            "ticks": self.tick,
            "wave": self.wave_index + 1,
            "waves_total": len(self.stage.waves),
            "player_level": self.player.level,
            "player_hp": self.player.hp,
            "kills": sum(1 for e in self.events if e["type"] == "kill"),
        }