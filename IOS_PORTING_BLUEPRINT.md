# 《亡灵杀手：夏侯惇》iOS 移植蓝图（P3：原版 Android → iOS）

> 基于真实 APK 逆向分析。数据来源：`z-hanzhe/undead-slayer-public` Releases `undead-slayer-arm64-v3.3.0.5.apk`（已下载 48MB，解包于 `/data/ios-build/us_apk_extracted/`）+ `kafuzhi/undead-slayer-xiahoudun-decompiled` 反编译源码。
> 日期：2026-12-12。

## 一、APK 身份与构建画像（已核实）

| 项 | 值 | 来源 |
|---|---|---|
| 包名 | **`com.nhncorp.skundeadck`**（NHN 原版包名） | aapt badging |
| 应用名 | 亡灵杀手:夏侯惇 | aapt `application-label` |
| 版本 | versionName **3.3.0.5** / versionCode 41 | aapt |
| 引擎 | **Unity 2022.3.62f3c1**（`2022.3/china_unity/release`） | libunity.so strings |
| 脚本后端 | **IL2CPP**（无 Assembly-CSharp.dll，逻辑编译入 `libil2cpp.so`） | Data/Managed 结构 |
| 架构 | arm64-v8a（`libil2cpp.so` 26MB + `libunity.so` 25MB + `libmain.so`+`libparkour.so`） | lib/ |
| SDK | minSdk 23 / targetSdk 35 / compileSdk 35 | aapt |
| 计费 | **`cn.cmgame.billing.api.GameOpenActivity`**（中手游 CMGE 计费 SDK，启动活动） | AndroidManifest |
| 存档 | **`com.nhncorp.skundeadck.SaveManageActivity`**（存档管理器，规格书"存档管理器"对应） | AndroidManifest |
| Unity 入口 | `unityplayer.UnityActivity` | AndroidManifest |

> 身份结论：包名 `com.nhncorp.skundeadck` + NHN + 2013 + 夏侯惇 + 三国亡灵世界观 → **确为 2013《亡灵杀手：夏侯惇》(Undead Slayer) 的现代移植构建**；CMGE 计费表明此构建经中手游渠道集成。非"离线动作"、非外传。

## 二、游戏完整结构（24 个 Unity 场景，已核实）

从 `globalgamemanagers` 提取的场景，印证规格书全部身份特征：

| 类别 | 场景 | 对应系统 |
|---|---|---|
| 剧情/故事模式 | `Intro` `Story` `Story_2` `Story_3` `Story_4` `Story_5` `Ending` | 故事模式 + 多章节剧情 + 结局 |
| 关卡/战斗 | `Stage` `Stage_ride` `Ready` `Loading` `Loading2` `Result` | 关卡（含坐骑关）+ 加载 + 结算 |
| 极限模式 | `Extreme` `Result_Extreme` | 极限模式（规格书"极限模式"） |
| 养成 | `Forge`(打造) `Skill`(技能) `General`(副将) `Pet`(宠物) `Status`(状态) `Archive`(图鉴/存档) | 武器/装备打造、技能、**副将**、**宠物**、状态、图鉴 |
| 坐骑 | `Stage_ride` `Result_ride` | **坐骑/骑马系统** |
| 社交/地图 | `Friends` `Map` | 好友、地图 |

> 与 kafuzhi 反编译 DB 表完全吻合：`DB_Stage`(关卡)/`DB_Boss`/`DB_Monster`/`DB_Skill`/`DB_Weapon`/`DB_EquipItem`/`DB_General`(副将)/`DB_Costume`(换装)/`DB_PetSkill`(宠物)/`DB_Scenario`(剧情)/`DB_Archive`；状态效果 `Burn/Freeze/Petrify/Shock/Pierced/Sk_Heal/BambooFin/Darken`；`Cha_Control_ride_horse`(坐骑)。

## 三、资源与数据规模（移植素材）

| 项 | 值 |
|---|---|
| `assets/bin/Data/` 总大小 | **126 MB** |
| sharedassets | **83 个**（sharedassets0–9 + split 分片；贴图/音频/预制体等） |
| 全局/关卡 | `globalgamemanagers`(+split0-2)、`level0`、`boot.config` |
| IL2CPP 元数据 | `Managed/Metadata/global-metadata.dat` **5.4 MB**（类型/方法元数据） |
| 托管资源 | `Managed/Resources/`：mscorlib / System.Data / System.Drawing / Newtonsoft.Json 的 .dll-resources.dat |
| 编译逻辑 | `libil2cpp.so` 26 MB（游戏 C# 逻辑的 IL2CPP→C++→arm64 编译产物） |

## 四、iOS 移植路径（按可行性排序）

### 路径 A（推荐）：重建 Unity 工程 → Unity 2022.3 iOS 构建
1. 用 `kafuzhi` 反编译的 338 个 C#（`Assets/Scripts/`）重建 Unity 工程脚本层（清理 IL 伪代码伪影，如 `{{`、`IL_XXXX:` 注释）。
2. 资源层：`Data/` 内 sharedassets/场景为**已构建序列化资源**，可经 AssetStudio/UABE 导出贴图/音频/预制体回灌 `Assets/`；或直接用 `Data/` 作运行时资源。
3. Unity 2022.3.62f3c1（china_unity）打开工程 → Build Settings 切 iOS → 生成 Xcode 工程/.app。
4. Linux 上 Unity Editor 可装 iOS Build Support 模块产出 .app；签名用 ldid/企业签或 Mac codesign。
- **工作量**：中-高（脚本清理 + 资源回灌 + 工程重建）。**保真度最高**（同引擎同版本重编）。

### 路径 B（无 Unity Editor）：手动组装 iOS .app
```
UndeadSlayer.app/
├── UndeadSlayer                 # 启动 Mach-O（Unity iOS launcher）
├── Frameworks/UnityFramework.framework/UnityFramework   # Unity 2022.3 iOS 引擎 + IL2CPP 运行时
├── Data/                        # ★ 直接移植 Android 的 Data/（126MB，平台无关）
│   ├── globalgamemanagers(+split) / level0 / boot.config
│   ├── sharedassets0-9(+split) / resources.assets / unity default resources
│   └── Managed/Metadata/global-metadata.dat
└── Info.plist
```
- `Data/` **100% 可移植**（Unity 序列化数据平台无关）。
- 需补：Unity 2022.3 **iOS 版 UnityFramework** + **iOS arm64 重编的 IL2CPP 游戏代码**（由路径 A 的 C# 经 IL2CPP 生成，或从 global-metadata + 反编译源码重编）。
- **工作量**：高（需取得/编出 Unity iOS framework 与 il2cpp 输出）。

### 路径 C：Mono 运行时 iOS 构建
- 将 kafuzhi C# 重编为 `Assembly-CSharp.dll` + 用 Unity iOS 的 Mono 后端 + 移植 `Data/`。
- 避开 IL2CPP 重编，但需把反编译 C# 恢复为可编译程序集。
- **工作量**：中。

## 五、关键结论

1. **`Data/`（126MB）可直接移植 iOS**——三条路径共用，画面/音效/关卡/养成资源无损。
2. **游戏逻辑在 `libil2cpp.so`（已编译）**；源码在 kafuzhi 反编译（338 C#）。iOS 需重编逻辑（A/C 路径）或补 iOS il2cpp（B 路径）。
3. **原版 32 位限制已被此现代构建绕开**：APK 为 arm64/Unity 2022.3，移植 iOS 天然 64 位，无原版 32 位兼容问题。
4. **存档**：`SaveManageActivity` + `DataSave`/`ConvertSaveData`（反编译）提供本地存档与迁移逻辑参考。
5. **在线要素**：CMGE 计费 + `HttpMsgManager`/`RankingManager`/Facebook（反编译）——移植 iOS 可剥离计费/排行/社交，保留单机核心。

## 六、工作量与难度估计

| 路径 | 工作量 | 难度 | 保真度 |
|---|---|---|---|
| A Unity 工程重建 | 中-高 | 中 | ★★★（同引擎重编） |
| B 手动组装 .app | 高 | 高 | ★★★（Data 无损，需 iOS framework） |
| C Mono 重编 | 中 | 中 | ★★☆ |

## 七、已知风险与对策

| 风险 | 对策 |
|---|---|
| 反编译 C# 含 IL 伪影，不能直接编译 | 清理 `{{`/`IL_XXXX:`/伪迭代器；或仅取数据表(DB_*)与逻辑骨架 |
| Data/ 资源为构建态，回灌工程需反序列化 | AssetStudio/UABE 导出贴图/音频/预制体 |
| Unity iOS framework 取得 | 用 Unity 2022.3 iOS Build Support 产出，或从任一 2022.3 iOS Unity 游戏提取 |
| IL2CPP iOS 重编 | 路径 A 由 Unity 自动重编；路径 B 需 il2cpp.out |
| 存档 32→64 位/版本迁移 | 参考 `ConvertSaveData`；移植时做格式兼容 |
| 无真机验证 | 待 iPhone 到位装 IPA 实测启动/存档/战斗 |