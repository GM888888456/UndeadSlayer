"""《亡灵杀手：夏侯惇》本地离线原型 — game 包。

纯 Python 标准库实现，完全离线；系统结构与原版对应关系见 local/README.md。
"""
from .combat import Battle, BattleError, compute_damage
from .config import (DEFAULT_SEED, DEFAULT_SLOT, MAX_ENHANCE_LEVEL, SAVE_VERSION,
                     SUPPORTED_SAVE_VERSIONS, exp_to_next)
from .equipment import (EquipmentError, can_enhance, can_forge, enhance,
                        enhance_cost, equip_item, forge, forge_cost,
                        gear_summary, load_recipes, unequip)
from .models import Enemy, Equip, GameState, Player
from .save import (SaveError, SaveNotFound, SaveVersionError, delete_save,
                   load_game, list_saves, new_game_state, save_game,
                   save_path, state_from_dict, state_to_dict)
from .skills import (SkillDef, can_use, get_skill, load_skills, resolve,
                     sync_unlocked_skills, unlocked_skills_for_level)
from .stages import (StageDef, available_stages, build_wave, is_unlocked,
                     load_enemies, load_stages, validate_all)

__all__ = [
    "Battle", "BattleError", "compute_damage",
    "Enemy", "Equip", "GameState", "Player",
    "SkillDef", "can_use", "get_skill", "load_skills", "resolve",
    "sync_unlocked_skills", "unlocked_skills_for_level",
    "StageDef", "available_stages", "build_wave", "is_unlocked",
    "load_enemies", "load_stages", "validate_all",
    "EquipmentError", "can_enhance", "can_forge", "enhance", "enhance_cost",
    "equip_item", "forge", "forge_cost", "gear_summary", "load_recipes", "unequip",
    "SaveError", "SaveNotFound", "SaveVersionError", "delete_save",
    "load_game", "list_saves", "new_game_state", "save_game", "save_path",
    "state_from_dict", "state_to_dict",
    "DEFAULT_SEED", "DEFAULT_SLOT", "MAX_ENHANCE_LEVEL", "SAVE_VERSION",
    "SUPPORTED_SAVE_VERSIONS", "exp_to_next",
]