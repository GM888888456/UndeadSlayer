# 《亡灵杀手：夏侯惇》本地离线原型（local/）

> 定位：NHN Corp. 2013 年 ARPG《Undead Slayer》（亡灵杀手：夏侯惇）iOS 1.5.2 的
> **可离线运行、可存档、有真实测试**的本地重实现原型。
>
> **32 位限制背景**：原版 iOS 1.5.2 为 32 位应用（armv7，支持 iPhone 3GS–5，最低 iOS 4.3），
> Apple 自 iOS 11 起彻底移除 32 位支持，因此**任何运行 iOS 11+ 的现代 iPhone 都无法安装/运行原版**。
> 详细判定见 [../COMPATIBILITY.md](../COMPATIBILITY.md)。本原型用纯 Python 标准库重实现核心玩法，
> 完全绕开该限制；第 7 节给出移植回 iOS（SwiftUI，64 位）的路径。

- 运行环境：Python ≥ 3.10，**仅标准库**，**零第三方依赖**，**零网络请求**。
- 战斗数值**确定**：所有随机性来自注入的 `random.Random`（种子持久化），同一种子必得同一结果。

---

## 1. 运行方法

```bash
cd local/

# 命令行完整演示（新游戏→打关→技能→打造/强化→升级→BOSS→存档→读档→通关）
python3 run.py                     # 默认种子 20130131、存档槽位 demo
python3 run.py --seed 7            # 换种子
python3 run.py --slot mysave       # 换存档槽位
python3 run.py --verbose           # 打印完整战斗日志

# 全部测试（unittest，69 个用例）
python3 -m unittest discover -s tests -v

# 直接当库用
python3 -c "from game import new_game_state, load_stages, Battle; \
s=new_game_state(); b=Battle(s.player, load_stages()['s1'], s.make_battle_rng(), s); \
print(b.run(), s.player.level)"
```

`run.py` 退出码：0 = 演示全部成功；1 = 数据错误/战斗失败/读档校验失败。
演示存档落在 `saves/save_demo.json`，可随时删除或换槽位重跑。

## 2. 目录结构

```
local/
├── README.md              # 本文件
├── run.py                 # 命令行演示入口（13 步闭环）
├── game/
│   ├── __init__.py        # 包导出
│   ├── config.py          # 全局常量：伤害浮动/经验曲线/强化公式/存档版本
│   ├── models.py          # Player / Enemy / Equip / GameState
│   ├── skills.py          # 22 个特技：数据驱动 + 效果结算（吸血/连斩/眩晕/buff…）
│   ├── combat.py          # tick 制战斗结算 + 确定性自动 AI
│   ├── stages.py          # 17 个关卡：主线/BOSS/副本/极限模式、波次、解锁链
│   ├── equipment.py       # 装备打造（7 配方）/强化（+10 上限）/穿戴
│   └── save.py            # JSON 存档：原子写入、版本校验、迁移钩子
├── data/
│   ├── skills.json        # 22 个特技定义
│   ├── enemies.json       # 8 种敌人（5 小怪 + 3 BOSS）+ 4 种材料
│   ├── stages.json        # 17 关：6 主线 + 3 BOSS + 1 副本 + 7 极限
│   └── equipment.json     # 7 个装备配方（武器/防具/饰品）
├── saves/                 # 存档目录（save_<slot>.json，自动创建）
└── tests/                 # unittest：6 个文件 69 用例
    ├── test_save.py        # 存档：往返/版本/损坏/原子写/槽位管理
    ├── test_combat.py      # 战斗：确定性/公式/波次/胜负/能量/冷却/升级
    ├── test_skills.py      # 特技：吸血/连斩/全体/眩晕/buff/治疗/解锁
    ├── test_stages.py      # 关卡：解锁链/极限倍率/BOSS/数据自检
    ├── test_equipment.py   # 装备：打造/强化/穿戴/上限/HP 夹取
    └── test_progression.py # 集成：经验曲线/续战/刷关/run.py 端到端回归
```

## 3. 原版系统 ↔ 本地实现对应

| 原版系统 | 本地实现 | 简化/桩说明 |
|---|---|---|
| 点触移动，靠近敌人自动普攻 | `combat.py` tick/回合结算：每 tick 玩家选 普攻/特技/调息，敌人随后行动 | 实时移动与碰撞 → “最前目标”选择 + 波次概念；自动普攻 → 玩家显式选择或内置自动 AI |
| 20+ 特技（跳跃吸血、连斩特技等） | `data/skills.json` **22 个**数据驱动特技：吸血、多段连斩（目标死亡自动顺延）、全体 AoE、眩晕、破防、攻防 buff、治疗、能量回复 | 原版技能树/升级消耗 → 简化为**按等级自动解锁**（Lv.1–20） |
| 主线关卡 + 波次 + BOSS 战 | `data/stages.json` 17 关：6 主线（虎牢关→五丈原）+ 3 BOSS（华雄/董卓/张角）+ 波次配置 | BOSS 用高数值怪差异化，未实现阶段切换/专属 AI |
| 极限模式 | `type=extreme` 关卡：敌人按倍率强化（HP×2.2/攻×1.5/防×1.3），奖励×2；需先通关对应主线 | 极限 BOSS（b3x）需通关最终 BOSS 解锁 |
| 副本（FB） | `fb_ancient_battle` 古战场材料副本：常驻、可重复刷 | 单一材料副本 |
| 装备打造/强化 | `equipment.py` + `data/equipment.json`：7 配方（铁剑/精钢剑/青釭剑/皮甲/铁甲/魂玉佩/白虎符），打造耗金币+材料；强化每级 +25% 基础属性，上限 +10 | 无随机词缀/套装；equip_id 按“同配方第 N 件”确定性生成 |
| 击杀奖励/升级成长 | 击杀得经验/金币/材料（掉率见 enemies.json）；经验曲线 `80×level²`；升级全回复 + 自动解锁特技 | — |
| 本地存档 | `save.py`：JSON + 原子写入（临时文件 + `os.replace`）+ 版本号 + 迁移钩子 | 原版平台存档（plist/SQLite 等）→ 统一 JSON |

## 4. 数值设计（全部确定性）

- **伤害** = 攻击 × (1 ± 20% 随机) − 防御，最低 1；随机数全部来自注入的 `random.Random`。
- **rng 种子** = `seed × 1000003 + battle_seq`（纯整数合成，跨 Python 版本稳定）；
  `seed` 与 `battle_seq` 都持久化 → **读档后战斗序列依然可复现**。
- **能量**：每 tick 回 8；特技耗能 12–60；“调息”动作 +15；冷却按 tick 计。
- **升级**：`exp_to_next(level) = 80 × level²`；每级 +20HP/+5攻/+3防/+10 能量，全额回复。
- **装备**：强化 n 级属性 = `int(基础值 × (1 + 0.25n))`；强化耗金 `80×(n+1)` + 铁石 `(n+1)`。

## 5. 存档说明

| 项 | 值 |
|---|---|
| 位置 | `local/saves/save_<slot>.json`（目录自动创建） |
| 格式 | JSON，含 `version`（当前 **1**）、`created_at`/`updated_at`、`seed`、`battle_seq`、角色全量、装备、关卡进度、胜负统计 |
| 原子性 | 临时文件写入 + `os.replace` 原子替换，崩溃不会留半截档 |
| 兼容性 | 未知版本抛 `SaveVersionError`；`_migrate()` 为未来版本的迁移钩子（当前未实现即报错） |
| API | `new_game_state / save_game / load_game / list_saves / delete_save` |

## 6. 测试（真实运行，非伪造）

```bash
python3 -m unittest discover -s tests -v     # 69 tests, OK
```

覆盖：存档往返/版本/损坏/原子写；战斗确定性（同种子日志逐行一致）/伤害公式/波次/胜负/
能量冷却/升级；吸血精确值/连斩段数/AoE/眩晕/buff 到期/治疗封顶；解锁链/极限倍率/BOSS；
打造扣除/强化上限/穿戴汇总/HP 夹取；以及 **run.py 端到端回归**（`test_progression.py`
直接调用 `run.main()` 断言退出码 0 与通关文案）。

## 7. 移植到 iOS（SwiftUI，64 位）路径

本项目所有模块都是无 UI 的纯逻辑，可按以下顺序直译（数据文件原样复用）：

1. **数据层原样打包**：`data/*.json` → iOS Bundle 资源，`Codable` + `JSONDecoder` 解析
   （字段结构不变：skills/enemies/stages/equipment 四张表）。
2. **模型 → Swift 结构体**：`Player/Enemy/Equip/GameState` → `struct + Codable`；
   `SkillDef/StageDef` 同理；装备槽位用 `enum Slot: String, Codable`。
3. **战斗引擎 → 纯 Swift 类**：`combat.py` 的 tick 循环、伤害公式、波次推进、自动 AI
   直译为 `BattleEngine`（无 UIKit 依赖），用 **XCTest** 对应本项目的 unittest
   （确定性用例：同种子断言日志/结果逐值一致）。
4. **随机数**：`random.Random(int_seed)` → 自定义 `SplitMix64`/`RandomSource`
   （`GKRandomSource` 不带种子接口），保留 `seed × K + battle_seq` 的合成方式与可复现性。
5. **存档**：JSON schema 不变 → `JSONEncoder/JSONDecoder` +
   `FileManager.default.urls(for: .documentDirectory, ...)`；原子写同样用
   “写临时文件 + `replaceItem(at:options:.withOverwriting)`”。版本号字段与迁移钩子直译。
6. **UI 层（新增）**：SwiftUI MVVM——关卡列表 / 战斗页（tick 日志 + 血条 + 技能按钮，
   按钮直接调 `BattleEngine.step(action)`）/ 打造强化页 / 存档管理页。
   之后可选：`SpriteKit` + `DragGesture` 把“点触移动”做回实时表现层，
   **结算层（本引擎）无需改动**——这正是分层的意义。
7. **64 位**：纯 Swift 重实现天然 arm64，部署目标可设 iOS 15+（或更低），
   彻底绕开原版 32 位限制（见 [../COMPATIBILITY.md](../COMPATIBILITY.md) §2）。

## 8. 与原版差异

| 项 | 原版（iOS 1.5.2） | 本地原型 |
|---|---|---|
| 操作 | 实时点触 ARPG | 回合/tick 结算 |
| 特技 | 20+，带升级/解锁消耗 | 22 个，按等级自动解锁，无升级 |
| 关卡 | 大量主线 + 副本 + 极限 | 6 主线 + 3 BOSS + 1 副本 + 7 极限 |
| 敌人 | 多种亡灵武将 + BOSS 机制 | 5 小怪 + 3 BOSS（数值差异化，无阶段机制） |
| 装备 | 打造/强化/掉落随机 | 7 配方 + 强化 +10，无词缀 |
| 存档 | 平台存档体系 | JSON 文件（saves/） |
| 数值 | NHN 线上数值（未公开） | 合理重构（原版数值无权威来源，见 ../VERSION_INFO.md） |

## 9. 已知简化/桩

- 无实时碰撞/靠近判定：“靠近自动普攻”简化为每 tick 对最前敌人行动。
- 冷却/buff 仅单场战斗内有效（战后重置）。
- 无装备出售/分解，无背包容量限制。
- BOSS 无阶段切换/专属技能 AI，仅高数值 + 必掉材料。
- 存档迁移钩子 `_migrate()` 未实现（当前仅版本 1）。
- 经济偏宽松（演示通关后金币上万），正式版需收紧奖励曲线。