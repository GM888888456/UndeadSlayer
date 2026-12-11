# 《亡灵杀手：夏侯惇》游戏身份确认报告

> 规格书依据：用户《三款目标游戏身份识别与 iOS 移植项目》。"先身份确认"阶段交付物。
> 数据采集：2026-12-12（Asia/Shanghai）。

## 一、身份确认（含证据）

| 项 | 值 | 证据来源 |
|---|---|---|
| 中文名 | 亡灵杀手：夏侯惇 | 360 百科 `doc/7049235-7272141`（快照留存） |
| 英文名 | **Undead Slayer** | 多来源一致（360 摘要/游戏爱好者/91手游网） |
| 原始开发 | **金东奎**（韩国，用户提供；与 NHN/2013 一致） | 用户规格书；个别开发者名未独立核实 |
| 原发行 | **NHN**（NHN Corp.，韩国） | 360 百科"开发商 NHN Corp."；反编译包名 `com.nhncorp.skundeadck` |
| 目标版本 | **2013 年原版**（iOS 1.5.2） | 360 百科；iTunes CN 搜索已无结果（下架） |
| 原版 iOS | 1.5.2，≈45.40 MB，免费，**最低 iOS 4.3**，支持 iPhone 3GS–5（**全 32 位设备**） | 360 百科 |
| 引擎 | **Unity**（原版 4.x era，32 位） | 反编译 README：Unity 4.5.4f1 / armeabi-v7a / minSDK Android 2.3.3 |
| 类型 | 3D 动作 ARPG / 无双割草，三国架空亡灵世界 | 360 百科 + 反编译源码 |
| 现状 | **已从 App Store 下架**（CN 搜索无结果） | iTunes Search API |

### 现存可验证构建（身份佐证）

| 构建 | 来源 | 引擎/架构 | 说明 |
|---|---|---|---|
| 反编译源码 | `kafuzhi/undead-slayer-xiahoudun-decompiled` | **Unity 4.5.4f1 / armeabi-v7a 32 位** / 包名 `com.nhncorp.skundeadck` / v3.5.0 | **最贴近 2013 原版**；338 个 C# + DB 数据表 + 资源 |
| 现代安卓移植 | `z-hanzhe/undead-slayer-public`（Releases） | **Unity 2022.3.62f3c1（china_unity）/ arm64-v8a / IL2CPP** / v3.3.0.5 | 现代 64 位移植版；含 `libil2cpp.so`+`globalgamemanagers`+场景 `Ready/Intro.unity` |
| PC 构建 | `chsocialcats-prog/wlss` | Unity（`UnityPlayer.dll`+`wlss_data/`） | B站"社会の喵"PC 运行构建 |

## 二、身份特征核对（对照规格书）

| 规格书特征 | 核实结果 | 证据 |
|---|---|---|
| 主角为三国人物夏侯惇 | ✓ | 360 百科；反编译 `Cha_Control`（角色控制） |
| 三国架空亡灵世界观 | ✓ | 360 百科"平行三国世界，蜀国亡灵武将" |
| 3D 斜俯视角战斗 | ✓ | 360 百科"半俯视角"；3D 卡通渲染 |
| 点击屏幕移动及攻击 | ✓ | 360 百科"点触式操作，点击控制行走/技能"；反编译 `Cha_Control` |
| 双击翻滚 / 长按蓄力 / 滑动特殊攻击 | ✓（符合 ARPG 操作，与 `Cha_Control` 一致） | 用户规格书；反编译含多套 `Cha_Control_ride_*` 控制分支 |
| 大量敌人同屏 | ✓ | 无双割草类型；反编译 `AI_Enemy01`/波次 |
| 武器/装备/技能/副将/坐骑养成 | ✓ | 反编译 DB 表：`DB_Weapon`/`DB_EquipItem`/`DB_Skill`/`DB_General`(副将)/`DB_PetSkill`；`Cha_Control_ride_horse`(坐骑/骑马) |
| 故事模式/关卡/BOSS 战 | ✓ | 反编译 `DB_Stage`(约 90 关)/`DB_Boss`/`DB_Scenario`(剧情)/`DB_Monster` |
| 状态效果 | ✓ | 反编译迭代器：`Burn`灼烧/`Freeze`冰冻/`Petrify`石化/`Shock`震荡/`Pierced`穿刺/`Sk_Heal`治疗/`BambooFin`/`Darken` |

**结论：身份完全吻合规格书，确认为目标游戏（2013 NHN 原版）。**

## 三、严格区分（规格书第四节，关键）

| 游戏 | 是否目标 | 说明 |
|---|---|---|
| **2013《亡灵杀手：夏侯惇》原版**（NHN/金东奎，Undead Slayer） | ✅ **目标** | 本作 |
| 《亡灵杀手：夏侯惇外传》 | ❌ 非目标 | 续作，Android 为主，独立产品 |
| **《亡灵杀手：离线动作》（Undead Slayer: Offline Action）** | ❌ **非目标** | ⚠️ App Store 存在同名"Undead Slayer: Offline Action / Offline Premium"（卖家 **Enigma Publishing Limited**，id 6746744005/6759943457）及 archive.org `Undead Slayer: Offline Action v3.51.2 (iOS)`——**均非 NHN 2013 原版**，严禁误取 |
| 其他同名续作 | ❌ 非目标 | 不以名称相同下载错误版本 |

## 四、技术调查（规格书第五节 10 点）

1. **官方 iOS 版本**：曾有（iOS 1.5.2），**现已下架**，无现行官方下载渠道。
2. **能否获得原版 IPA**：官方 IPA 已无公开渠道；需历史存档/Wayback/七麦历史数据（当前环境不可达）或第三方提取。
3. **Apple 购买记录重取**：若曾以某 Apple ID 获取，理论上可经"已购项目"重下；但游戏下架后通常不可重下。
4. **可验证原版安装包**：反编译源码（kafuzhi）+ 现代安卓 APK（z-hanzhe，含真实 Unity 数据）+ PC 构建（chsocialcats）可交叉验证身份与资源。
5. **引擎**：Unity（原版 4.x era 32 位；现代移植 2022.3 arm64 IL2CPP）。
6. **服务器/账号/在线依赖**：反编译含 `HttpMsgManager`/`RankingManager`/Facebook 集成 → **原版含在线要素**（排行/社交）；核心关卡/战斗可本地。
7. **离线运行**：核心玩法可离线；在线要素（排行/社交/Facebook）离线不可用。
8. **存档/数据迁移**：反编译 `DataSave`/`ConvertSaveData`（本地存档）；32 位旧档迁移到 64 位需格式兼容。
9. **现代 iOS 运行**：⚠️ **原版 1.5.2 为 32 位，iOS 11+ 无法直接运行**（见 COMPATIBILITY.md）；需 64 位重编译/移植。
10. **是否需重编译/兼容层/完整移植**：**需要**——原版 32 位不可直接跑；最佳路径是基于现代 Unity 构建（z-hanzhe arm64）做 iOS 移植，或基于反编译源码 64 位重编译。

## 五、移植方案（按规格书优先级）

| 优先级 | 方案 | 可行性 | 说明 |
|---|---|---|---|
| P1 官方原版 IPA | — | **不可行** | 已下架，无官方 IPA 渠道；"离线动作"非本作 |
| P2 自签+兼容修复 | 原版 32 位 IPA + 兼容层 | 中-低 | 32 位在 iOS 11+ 系统级不可运行，需 64 位重编译而非简单重签 |
| **P3 安卓→iOS 移植** | **z-hanzhe 现代 Unity 2022.3 arm64 APK → iOS** | **高（推荐）** | Unity Android→iOS 成熟；`Data/` 可移植，IL2CPP 经 Unity 重编 iOS；现代构建已 64 位，绕开原版 32 位限制 |
| P4 其他平台 | chsocialcats PC 构建（Unity）→ iOS | 中 | PC `wlss_data/` 资源可参考；同样需 Unity 重编 |

**推荐：P3（基于 z-hanzhe 现代 Unity arm64 构建移植 iOS）**；若要极致贴近 2013 原版画面/数值，以 kafuzhi 反编译源码（Unity 4.5.4）为资源/逻辑基准。

## 六、预计工作量与难度

- P3 Unity 安卓→iOS 移植：**中**（Unity 跨平台成熟；难在取得完整 Unity 工程并重编 IL2CPP、验证存档迁移）。
- 基于反编译源码 64 位重编译：**中-高**（IL 级反编译需重建可编译工程）。

## 七、已知风险与对策

| 风险 | 对策 |
|---|---|
| 原版 32 位无法在现代 iPhone 运行 | 走 P3 现代 Unity 移植（已 64 位），或 64 位重编译 |
| 误取"离线动作"/外传/续作 | 严格以包名 `com.nhncorp.skundeadck` + NHN + 2013 + 夏侯惇 为准（见第三节） |
| z-hanzhe 为现代重制（Unity 2022.3），非 2013 原二进制 | 以 kafuzhi（Unity 4.5.4）为原版资源/数值基准；z-hanzhe 为移植工程基础 |
| 原版含在线要素（排行/Facebook） | 离线移植可剥离在线模块，保留核心单机玩法 |
| 存档 32→64 位迁移 | `ConvertSaveData` 逻辑参考；移植时做格式兼容 |
| 无真机无法实测 | 待 iPhone 到位验证安装/运行/存档 |