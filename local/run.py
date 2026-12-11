#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""《亡灵杀手：夏侯惇》(Undead Slayer) 本地离线版 — 命令行演示。

演示闭环（全程离线、固定种子可复现）：
    新游戏 → 第一关 → 第二关 → 材料副本 → BOSS·华雄 → 装备打造/强化
    → 第三关 → BOSS·董卓 → 存档 → 读档校验 → 第四/五/六关 → 最终BOSS·张角 → 总结

用法：
    python3 run.py                    # 完整演示
    python3 run.py --seed 7           # 指定随机种子
    python3 run.py --slot mysave      # 指定存档槽位
    python3 run.py --verbose          # 打印完整战斗日志（默认只打印关键事件）

退出码：0 = 演示全部成功；1 = 数据错误 / 战斗失败 / 读档校验失败。
"""
from __future__ import annotations

import argparse
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

from game.combat import Battle
from game.equipment import can_enhance, can_forge, enhance, equip_item, forge, load_recipes
from game.save import delete_save, list_saves, load_game, new_game_state, save_game, save_path
from game.skills import can_use, get_skill
from game.stages import load_stages, validate_all

# 非 verbose 模式下打印的日志关键字
KEY_PATTERNS = ("[特技]", "✗", "◆", "[波次]", "[BOSS]", "通关", "阵亡", "★", "══")


# ---------------------------------------------------------------- 输出工具
def banner(title: str) -> None:
    print()
    print("━" * 66)
    print(f"◆ {title}")
    print("━" * 66)


def show_player(p, prefix: str = "角色") -> None:
    print(f"  {prefix}: Lv.{p.level} {p.name} | HP {p.hp}/{p.total_max_hp} | "
          f"攻 {p.attack}(+{p.gear_attack}) 防 {p.defense}(+{p.gear_defense}) | "
          f"能量 {p.energy}/{p.max_energy} | 金币 {p.gold} | 材料 {p.materials}")


def fight(state, stage_id: str, verbose: bool = False) -> Battle:
    """打一场战斗（自动 AI 策略），打印日志并返回 Battle 对象。"""
    stage = load_stages()[stage_id]
    battle = Battle(state.player, stage, state.make_battle_rng(), state)
    patterns = KEY_PATTERNS + (("←",) if stage.type == "boss" else ())
    banner(f"战斗：{stage.name} [{stage.id}]")
    if stage.desc:
        print(f"  （{stage.desc}）")
    while battle.status == "running":
        battle.step(battle.auto_action())
    for line in battle.log:
        if verbose or any(k in line for k in patterns):
            print("  " + line)
    s = battle.summary()
    print(f"  结果: {s['status'].upper()}（{s['ticks']} tick，波次 {s['wave']}/{s['waves_total']}，"
          f"击杀 {s['kills']}，角色 Lv.{s['player_level']} HP {s['player_hp']}）")
    return battle


def won(battle: Battle) -> bool:
    return battle.status == "won"


def fail(battle: Battle) -> int:
    print(f"\n[失败] 关卡 {battle.stage.id} 未通关（{battle.status}）。演示中止。")
    return 1


# ---------------------------------------------------------------- 装备辅助
def _gear_power(item) -> float:
    """装备强度评分（与配方评分同口径，用于比较是否值得打造）。"""
    return item.attack() * 2 + item.defense() * 2 + item.hp() // 2


def _recipe_power(recipe: dict) -> float:
    base = recipe.get("base", {})
    return base.get("attack", 0) * 2 + base.get("defense", 0) * 2 + base.get("hp", 0) // 2


def try_forge_best(state, slot: str) -> None:
    """为指定槽位打造并穿戴“买得起且更强”的最佳装备。"""
    p = state.player
    recipes = [r for r in load_recipes().values() if r["slot"] == slot]
    recipes.sort(key=_recipe_power, reverse=True)
    cur_id = p.equipped.get(slot)
    cur = p.find_equip(cur_id) if cur_id else None
    for r in recipes:
        if cur is not None and _gear_power(cur) >= _recipe_power(r):
            continue  # 现有装备不弱于它，跳过
        ok, reason = can_forge(p, r["id"])
        if not ok:
            print(f"  [打造] 「{r['name']}」暂缓：{reason}")
            continue
        equip = forge(p, r["id"])
        equip_item(p, equip)
        print(f"  [打造] 成功！获得并穿戴「{equip.name}」"
              f"（攻 +{equip.attack()} 防 +{equip.defense()} 命 +{equip.hp()}）")
        return
    print(f"  [打造] 槽位 {slot}：暂无可打造/更优的装备")


def try_enhance(state, slot: str, times: int = 1) -> None:
    """强化指定槽位的装备 times 次（资源不足则停止）。"""
    p = state.player
    for _ in range(times):
        eid = p.equipped.get(slot)
        item = p.find_equip(eid) if eid else None
        if item is None:
            print(f"  [强化] 槽位 {slot} 没有穿戴装备，跳过")
            return
        ok, reason = can_enhance(p, item)
        if not ok:
            print(f"  [强化] 「{item.name}」停止：{reason}")
            return
        enhance(p, item)
        print(f"  [强化] 「{item.name}」 → +{item.level}"
              f"（攻 {item.attack()} 防 {item.defense()} 命 {item.hp()}）")


# ---------------------------------------------------------------- 主流程
def main(argv=None) -> int:
    parser = argparse.ArgumentParser(description="《亡灵杀手：夏侯惇》本地离线演示")
    parser.add_argument("--seed", type=int, default=20130131, help="随机种子（默认 20130131）")
    parser.add_argument("--slot", default="demo", help="存档槽位（默认 demo）")
    parser.add_argument("--verbose", action="store_true", help="打印完整战斗日志")
    args = parser.parse_args(argv)

    print("=" * 66)
    print("《亡灵杀手：夏侯惇》(Undead Slayer) · 本地离线原型演示")
    print("原版：NHN Corp. 2013 / iOS 1.5.2 为 32 位应用，现代 iPhone（iOS 11+）无法运行，")
    print("      详见 ../COMPATIBILITY.md；本原型为纯 Python 标准库离线重实现。")
    print(f"种子={args.seed}  存档槽位={args.slot}  确定性数值（注入 random.Random）")
    print("=" * 66)

    # 0) 数据自检
    errors = validate_all()
    if errors:
        for e in errors:
            print(f"[数据错误] {e}")
        return 1
    print(f"[数据自检] 关卡 {len(load_stages())} 个 / 敌人模板 / 波次 / 解锁链 校验通过")

    # 1) 新游戏
    banner("第 1 步 / 新游戏")
    state = new_game_state(seed=args.seed)
    show_player(state.player)
    print(f"  初始特技: {'、'.join(get_skill(s).name for s in state.player.skills)}")
    locked = get_skill("slayer_sign")
    ok, reason = can_use(state.player, locked, {})
    print(f"  [演示] 终极特技「{locked.name}」(Lv.{locked.unlock_level} 解锁): "
          f"可用={ok}（{reason}）")

    # 2) 第一关（verbose 展示完整机制）
    b = fight(state, "s1", verbose=True)
    if not won(b):
        return fail(b)
    ok, reason = can_use(state.player, get_skill("leap_leech"), b.cooldowns)
    print(f"  [演示] 战后立刻复用「跳跃吸血」: 可用={ok}" + (f"（{reason}）" if reason else ""))

    # 3) 第二关
    b = fight(state, "s2")
    if not won(b):
        return fail(b)

    # 4) 材料副本（可重复）
    b = fight(state, "fb_ancient_battle")
    if not won(b):
        return fail(b)

    # 5) BOSS·华雄
    b = fight(state, "b1")
    if not won(b):
        return fail(b)

    # 6) 装备打造与强化
    banner("第 6 步 / 装备打造与强化（消耗金币/材料，属性永久提升）")
    try_forge_best(state, "weapon")
    try_forge_best(state, "armor")
    try_forge_best(state, "trinket")
    try_enhance(state, "weapon", times=2)
    show_player(state.player, "整备后")

    # 7) 第三关
    b = fight(state, "s3")
    if not won(b):
        return fail(b)

    # 8) BOSS·董卓
    b = fight(state, "b2")
    if not won(b):
        return fail(b)

    # 9) 存档
    banner("第 9 步 / 存档（JSON + 原子写入，saves/ 目录）")
    path = save_game(state, args.slot)
    print(f"  已保存 → {path}")
    for s in list_saves():
        print(f"    - 槽位 {s['slot']}: v{s['version']} Lv.{s['level']} "
              f"通关 {s['cleared']} 关（{s['updated_at']}）")

    # 10) 读档校验（重开数据不丢）
    banner("第 10 步 / 读档校验（模拟重开游戏）")
    loaded = load_game(args.slot)
    checks = [
        ("等级/经验", (loaded.player.level, loaded.player.exp) == (state.player.level, state.player.exp)),
        ("生命/金币", (loaded.player.hp, loaded.player.gold) == (state.player.hp, state.player.gold)),
        ("材料/特技", (loaded.player.materials, loaded.player.skills) == (state.player.materials, state.player.skills)),
        ("装备与强化", [(e.equip_id, e.level) for e in loaded.player.inventory]
                    == [(e.equip_id, e.level) for e in state.player.inventory]),
        ("穿戴槽位", loaded.player.equipped == state.player.equipped),
        ("关卡进度", loaded.cleared_stages == state.cleared_stages),
        ("战斗序号", loaded.battle_seq == state.battle_seq),
    ]
    all_ok = all(ok for _, ok in checks)
    for name, ok in checks:
        print(f"  {'✓' if ok else '✗'} {name}一致")
    if not all_ok:
        print("[失败] 读档校验未通过！")
        return 1
    state = loaded
    print("  读档成功，以下战斗从读档状态继续（验证存档闭环）")

    # 11) 最终冲刺：第四/五/六关 + 最终 BOSS
    banner("第 11 步 / 主线冲刺（从读档状态继续：长坂坡→赤壁→五丈原→最终BOSS）")
    for sid in ("s4", "s5", "s6", "b3"):
        b = fight(state, sid, verbose=(sid == "b3"))
        if not won(b):
            return fail(b)

    # 12) 战后整备：用最终战获得的充裕资源强化装备（展示强化提升属性闭环）
    banner("第 12 步 / 战后整备（装备强化：消耗金币/材料，每级 +25% 基础属性）")
    try_enhance(state, "weapon", times=2)
    try_enhance(state, "armor", times=1)
    show_player(state.player, "强化后")

    # 13) 总结
    banner("第 13 步 / 总结")
    save_game(state, args.slot)   # 最终进度再次落盘
    show_player(state.player, "最终")
    main_chain = ["s1", "s2", "b1", "s3", "b2", "s4", "s5", "s6", "b3"]
    cleared = state.cleared_stages
    print(f"  已通关卡（{len(cleared)}）: {', '.join(cleared)}")
    if all(s in cleared for s in main_chain):
        print("  ★ 主线与全部 BOSS 关卡通关！夏侯惇荡平幽冥，恢复人间安宁。")
    print(f"  战绩: 胜 {state.stats['wins']} / 负 {state.stats['losses']}")
    print(f"  存档文件: {save_path(args.slot)}（重新运行游戏即可读档继续）")
    print(f"  极限模式提示: 通关对应主线后可挑战 s1x~s6x / b3x（敌人更强、奖励翻倍）")
    return 0


if __name__ == "__main__":
    sys.exit(main())