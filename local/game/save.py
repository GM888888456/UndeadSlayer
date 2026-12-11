"""本地存档：JSON 序列化 + 原子写入 + 版本管理。

- 存档位置：local/saves/save_<slot>.json（目录不存在会自动创建）；
- 格式版本：SAVE_VERSION（当前 1），state_from_dict 校验版本，
  旧版本走 _migrate() 迁移钩子（当前无旧版本，未实现即报错）；
- 写入采用“临时文件 + os.replace”原子替换，避免写到一半损坏存档；
- seed 与 battle_seq 一并持久化，读档后战斗序列依然可复现。
"""
from __future__ import annotations

import json
import os
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import List

from . import skills as skill_lib
from .config import (DEFAULT_SEED, DEFAULT_SLOT, SAVE_VERSION,
                     SAVES_DIR, SUPPORTED_SAVE_VERSIONS)
from .models import Equip, GameState, Player


class SaveError(Exception):
    """存档相关错误基类。"""


class SaveNotFound(SaveError):
    """指定槽位的存档不存在。"""


class SaveVersionError(SaveError):
    """存档版本不兼容（未知版本 / 需要迁移但未实现）。"""


def _now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


# ---------------------------------------------------------------- 序列化
def equip_to_dict(e: Equip) -> dict:
    return {
        "equip_id": e.equip_id, "recipe_id": e.recipe_id, "name": e.name,
        "slot": e.slot, "rarity": e.rarity,
        "base_attack": e.base_attack, "base_defense": e.base_defense,
        "base_hp": e.base_hp, "level": e.level,
    }


def equip_from_dict(d: dict) -> Equip:
    return Equip(
        equip_id=d["equip_id"], recipe_id=d["recipe_id"], name=d["name"],
        slot=d["slot"], rarity=d.get("rarity", "common"),
        base_attack=d.get("base_attack", 0), base_defense=d.get("base_defense", 0),
        base_hp=d.get("base_hp", 0), level=d.get("level", 0),
    )


def state_to_dict(state: GameState) -> dict:
    p = state.player
    return {
        "version": SAVE_VERSION,
        "title": "亡灵杀手：夏侯惇 本地存档",
        "created_at": state.created_at,
        "updated_at": state.updated_at or _now(),
        "seed": state.seed,
        "battle_seq": state.battle_seq,
        "stats": dict(state.stats),
        "cleared_stages": list(state.cleared_stages),
        "player": {
            "name": p.name, "level": p.level, "exp": p.exp,
            "hp": p.hp, "max_hp": p.max_hp,
            "attack": p.attack, "defense": p.defense,
            "energy": p.energy, "max_energy": p.max_energy,
            "gold": p.gold,
            "materials": dict(p.materials),
            "skills": list(p.skills),
            "inventory": [equip_to_dict(e) for e in p.inventory],
            "equipped": dict(p.equipped),
        },
    }


def state_from_dict(data: dict) -> GameState:
    version = data.get("version")
    if version not in SUPPORTED_SAVE_VERSIONS:
        raise SaveVersionError(
            f"存档版本 {version!r} 不受支持（当前支持：{list(SUPPORTED_SAVE_VERSIONS)}）")
    if version < SAVE_VERSION:
        data = _migrate(data, version)
    pd = data["player"]
    player = Player(
        name=pd["name"], level=pd["level"], exp=pd["exp"],
        hp=pd["hp"], max_hp=pd["max_hp"], attack=pd["attack"],
        defense=pd["defense"], energy=pd["energy"], max_energy=pd["max_energy"],
        gold=pd.get("gold", 0), materials=dict(pd.get("materials", {})),
        skills=list(pd.get("skills", [])),
        inventory=[equip_from_dict(e) for e in pd.get("inventory", [])],
        equipped=dict(pd.get("equipped", {})),
    )
    return GameState(
        player=player, seed=data["seed"],
        cleared_stages=list(data.get("cleared_stages", [])),
        battle_seq=data.get("battle_seq", 0),
        stats=dict(data.get("stats", {"wins": 0, "losses": 0})),
        created_at=data.get("created_at", ""),
        updated_at=data.get("updated_at", ""),
    )


def _migrate(data: dict, from_version: int) -> dict:
    """存档迁移钩子：把旧版本数据升级到 SAVE_VERSION。

    当前只有版本 1，无需迁移；未来新增版本 2 时在此实现字段转换。
    """
    raise SaveVersionError(f"存档迁移未实现：v{from_version} → v{SAVE_VERSION}")


# ---------------------------------------------------------------- 读写
def save_path(slot: str, directory=None) -> Path:
    directory = Path(directory) if directory else SAVES_DIR
    return directory / f"save_{slot}.json"


def new_game_state(seed: int = DEFAULT_SEED, name: str = "夏侯惇") -> GameState:
    """新游戏：基础属性角色 + 按等级解锁初始特技 + 启动资源。"""
    now = _now()
    player = Player(name=name)
    player.gold = 200
    player.materials = {"iron_ore": 2}
    skill_lib.sync_unlocked_skills(player)   # Lv.1 解锁的铁剑式/跳跃吸血
    return GameState(player=player, seed=seed, created_at=now, updated_at=now)


def save_game(state: GameState, slot: str = DEFAULT_SLOT, directory=None) -> Path:
    """原子写入存档，返回存档文件路径。"""
    directory = Path(directory) if directory else SAVES_DIR
    directory.mkdir(parents=True, exist_ok=True)
    state.updated_at = _now()
    data = state_to_dict(state)
    path = save_path(slot, directory)
    fd, tmp = tempfile.mkstemp(dir=str(directory), prefix=".tmp_save_", suffix=".json")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=2)
        os.replace(tmp, path)          # 原子替换
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise
    return path


def load_game(slot: str = DEFAULT_SLOT, directory=None) -> GameState:
    """读取存档；不存在/损坏/版本不符时抛出对应 SaveError 子类。"""
    path = save_path(slot, directory)
    if not path.exists():
        raise SaveNotFound(f"存档不存在: {path}")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except json.JSONDecodeError as exc:
        raise SaveError(f"存档文件损坏（非法 JSON）: {path}") from exc
    try:
        return state_from_dict(data)
    except KeyError as exc:
        raise SaveError(f"存档文件缺少字段: {exc}") from exc


def list_saves(directory=None) -> List[dict]:
    """列出目录下全部存档的元信息（不构建完整状态）。"""
    directory = Path(directory) if directory else SAVES_DIR
    result = []
    if not directory.exists():
        return result
    for path in sorted(directory.glob("save_*.json")):
        try:
            data = json.loads(path.read_text(encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        player = data.get("player", {})
        result.append({
            "slot": path.stem[len("save_"):],
            "version": data.get("version"),
            "updated_at": data.get("updated_at", ""),
            "level": player.get("level"),
            "cleared": len(data.get("cleared_stages", [])),
        })
    return result


def delete_save(slot: str, directory=None) -> bool:
    path = save_path(slot, directory)
    if path.exists():
        path.unlink()
        return True
    return False