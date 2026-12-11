"""全局配置与常量。

所有模块共享这些常量，保证数值一致性与可测试性。
仅使用 Python 标准库，完全离线，无任何网络请求。
"""
from __future__ import annotations

from pathlib import Path

# ---------------------------------------------------------------- 路径
LOCAL_DIR = Path(__file__).resolve().parent.parent   # local/
DATA_DIR = LOCAL_DIR / "data"                        # 静态数据（JSON）
SAVES_DIR = LOCAL_DIR / "saves"                      # 本地存档目录

# ---------------------------------------------------------------- 存档
GAME_TITLE = "亡灵杀手：夏侯惇 · 本地离线原型"
SAVE_VERSION = 1                    # 当前存档格式版本
SUPPORTED_SAVE_VERSIONS = (1,)      # 可读取的版本（迁移钩子见 save._migrate）
DEFAULT_SLOT = "slot1"
DEFAULT_SEED = 20130131             # 默认随机种子（取自原版发行年月 2013-01）

# ---------------------------------------------------------------- 战斗
DAMAGE_VARIANCE = 0.2          # 伤害浮动 ±20%（由注入的 rng 决定，保证确定）
ENERGY_REGEN_PER_TICK = 8      # 每 tick 能量回复
WAIT_ENERGY_RESTORE = 15       # “调息”动作额外回复的能量
MAX_TICKS_PER_BATTLE = 400     # 单场战斗 tick 上限（防死循环；超时判负）

# ---------------------------------------------------------------- 成长曲线
EXP_BASE = 80                  # 升到下一级所需经验 = EXP_BASE * level^2
LEVEL_UP_GROWTH = {            # 每级成长值
    "max_hp": 20,
    "attack": 5,
    "defense": 3,
    "max_energy": 10,
}

# ---------------------------------------------------------------- 装备
MAX_ENHANCE_LEVEL = 10         # 装备最高强化等级
ENHANCE_STAT_GROWTH = 0.25     # 每级强化提升 25% 基础属性
ENHANCE_GOLD_BASE = 80         # 强化金币 = 基础值 * (当前等级+1)
ENHANCE_MATERIAL = "iron_ore"  # 强化消耗材料
SLOT_ORDER = ("weapon", "armor", "trinket")  # 装备槽位


def exp_to_next(level: int) -> int:
    """从 level 升到 level+1 所需总经验。"""
    return EXP_BASE * level * level