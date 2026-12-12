# 《亡灵杀手：夏侯惇》(Undead Slayer) 魔改包调研报告

调研时间：2026-12-12 · 调研者：undeadslayer-mod (subagent)
目标身份：NHN Corp. / 金东奎 / 2013 / Android 包名 `com.nhncorp.skundeadck` / iOS 1.5.2 (32位, 已下架)
⚠️ 已排除：《亡灵杀手：离线动作》(Enigma, com.undeadslayer.athree.epl.as)、外传、续作、PSV 掌机版（非目标形态）

---

## 一、z-hanzhe APK 验证结果（/data/ios-build/undead-slayer.apk）

**结论：✅ 魔改包确认，可直接安装（arm64, Android 6+）。这是"现代安卓移植版"（Unity 2022 重制），非 2013 原二进制。**

### 1. 包体信息（aapt dump badging）
| 项 | 值 |
|---|---|
| 包名 | `com.nhncorp.skundeadck` ✓（与已知安卓包名一致） |
| 版本 | versionName **3.3.0.5** / versionCode 41 |
| 标签 | 亡灵杀手:夏侯惇 |
| 启动 Activity | `cn.cmgame.billing.api.GameOpenActivity`（计费壳入口，魔改特征） |
| SDK | minSdk 23 (Android 6) / target 35 (Android 15) / compileSdk 35 → "安卓14+优化"属实 |
| 架构 | 仅 `arm64-v8a`（native-code 确认） |
| 引擎 | **Unity 2022.3.62f3c1 IL2CPP**（libunity.so 内字符串确认；libil2cpp.so 27MB、libparkour.so=Unity 2022+ 入口库、global-metadata.dat 5.4MB）；Gradle 7.4.2 构建 |
| 签名 | **Android Debug 证书**（CN=Android Debug，2026-03-06 签发，SHA256 DF:C8:10...:02）→ 重打包重签，非 NHN 原签 |
| 大小 | 50,093,024 B（与 GitHub release 及作者夸克"历史版本"里 v3.3.0.5 完全一致） |

### 2. 魔改特性证据（逐项确认）
**① 免费内购（假计费层）**
- dex：`cn/cmgame/billing/api/GameOpenActivity`（launchable）、`com/pay/cm/CMPay`、`com/nhncorp/pay/outinterface/PayOutInterface`、`m_FakeListener`（假监听器直接回调成功）
- IL2CPP metadata：`'cmIap'/'cmmIap'/'ctIap'/'cuIap'/'payType'` JSON 键；购买类型枚举 `buyGem/buycoin/buyWeapon/buyKey/buyCostume/buyAcce/buyAllAcce/revive`；`Assets\Scripts\Assembly-CSharp\PurchaseLog.cs`；"Do you want to move to the purchase page now?Not enough jade."（原购玉文案保留）
- 原版中国 SDK 残留：`com.nhncorp.ads.wdj.WdjAds`、`com.pay.qihoo.QihooPay`、`doLoginQihoo`（360/豌豆荚计费残迹，已被 CMPay 取代）

**② 存档管理器 + 内置完美存档**
- dex：`SaveManageActivity` / `SaveSlots(+Slot)` / `SaveSlotDragList` / `SaveManageText` / `WlssApplication`；字符串 `wlss-save`、`EXPORT_SUCCESS`/`IMPORT_SUCCESS`、"Delete save \"%s\"?"、"At least one save must remain."→ 完整存档槽 UI（导入/导出/拖拽排序/删除/重命名）
- `assets/perfect.wlss`（6390 B，JSON，format=wlss-save v1，slotName=**"完美存档"**，exportedAt=2026-10-16）：
  - `charge=false`、`n17=200000`（曲玉 20 万）、`n54=99999`
  - `enemykill/grappling/exattack=9999`、`bosskill=999×12`、`skill_use=999×19`
  - 武器/宝物/档案/军旗全满（`n13/n53/n41` 等 49999/9999 级数值、`treasure/archive` 全 1、`staff=5×30`）
  - 技能槽 `skill_slot=15|16|17|18|19`、`n15` 108 槽全 111

**③ 仓库自述**（GitHub API 拉取）："《亡灵杀手:夏侯惇》现代安卓手机移植版，移植效果十分完美，已做全面屏适配不存在拉伸问题，**支持免费内购**，编写了**存档管理器内置一份完美存档**" —— 与包内证据完全吻合。

### 3. 可信度：★★★★★（高）
源码仓库公开（z-hanzhe/undead-slayer-public）、release 可溯（v3.3.0 ~ v3.3.0.5）、包内证据与自述互证、作者 B 站账号（丿蓝火灬）持续维护分发。
注意：metadata 中残留国际版英文/韩文文案与 `com.nhncorp.skundeadgr` 引用 → 移植素材为中文版+国际版混合来源；包名/标签用中文版身份。

---

## 二、魔改包来源清单

### A. z-hanzhe/undead-slayer-public（GitHub，作者主发布渠道）★★★★★
- 直链：`https://github.com/z-hanzhe/undead-slayer-public/releases/download/v3.3.0.5/undead-slayer-arm64-v3.3.0.5.apk`（50,093,024 B，**已下载验证**）
- 其余 release：v3.3.0（52MB，含全架构?）/ v3.3.0.1 / .2 / .3 / .4（均 arm64，49.5~50.1MB）
- 形态 APK · 魔改：免费内购+存档管理器+完美存档+全面屏 · 可信度：高

### B. 作者三网盘分发（B站 丿蓝火灬 = z-hanzhe/hanzhe，BV1LPnM6NEAA 置顶评论，67 赞）★★★★★
作者 = "丿蓝火灬"（B站）= "hanzhe"（蓝奏/GitHub），演示视频 BV1LPnM6NEAA（1.5万播放）描述与移植版特性完全一致。
- **蓝奏**：`https://hanzhe.lanzouw.com/b02aa2hdmd` 提取码 `8ink` → 内含 **undead-slayer-arm64-v3.3.0.21.apk（66.5MB，8 天前上传 = 最新版）**
  - API 实测：文件夹列表可见该文件（fid iTDkt4ib5rlc，内部 fid 334812262）；ajaxfiles/ajax.php 直链流程走通到最后一跳但 ajax.php 持续 `?SignError`（疑缓存/风控），**浏览器打开链接可正常下载**
- **百度**：`https://pan.baidu.com/s/1HdTiXuy7H1sLPRAnZkHtUg` 提取码 `epoq`（shareid=28187224468, uk=1102839900504；根目录 `/全部资源/游戏资源/亡灵杀手`，子目录需登录浏览）
- **夸克**：`https://pan.quark.cn/s/f20c03864bb5` 提取码 `MNLq`（作者"夸父*着日"）→ "亡灵杀手"文件夹：**v3.3.0.21.apk（69,718,540 B）+ "历史版本"文件夹 21 个版本**（v3.3.0 ~ v3.3.0.20；其中 v3.3.0.5=50,093,024 B 与 GitHub 完全一致）
  - stoken/文件列表已 API 拉取成功；游客直下被 401 拦（"pc web guest only allows single image"），需夸克登录转存
- QQ 交流群：1129906782

### C. 阳光的酥皮 优化版（B站 BV1s9Q5Y9Eks，11.1万播放）★★★☆☆（中，链接未核实）
- 标题"补档，《亡灵杀手：夏侯惇》优化版。支持安卓14+"（aid=114144393038265，2025-03 发布）
- 简介："到我主页置顶动态自取或者直接私我即可" —— 置顶动态接口（polymer/web-dynamic/v1/feed/space?host_mid=17422736）持续 412，未能取到网盘链接；评论区 416 条扫描无网盘链接（仅 UP 带货置顶）
- 需用户浏览器登录 B 站查看其置顶动态。特性描述（安卓14+优化）与 z-hanzhe 移植版/丿蓝火灬版高度相似，疑同源或同好二改

### D. 三心二十意 夸克分享（B站 BV1eiyZY6EJn）★★★☆☆（中，第三方搬运，未验证内容）
- `https://pan.quark.cn/s/4f7718550bef`（无提取码；stoken 已取到，标题"《亡灵杀手：夏侯惇》优化版"）
- API 列出的文件（**经典老魔改 APK 合集**）：
  - `亡灵杀手：夏侯惇.apk`（45,955,944 B）
  - `亡灵杀手：夏侯惇（初始50级）.apk` / `（初始199级）.apk`（各 45,923,176 B）—— 改初始等级版
  - `亡灵杀手：夏侯惇_内购3.5.0.apk`（44,070,393 B，×3 份）—— **内购版 v3.5.0**（对应 kafuzhi 反编译的 v3.5.0 国版 APK，versionCode 36）
  - `亡灵杀手夏侯惇.apk`（49,929,023 B）
  - `亡灵杀手外传_大量货币 解锁贵族7 2.12.0.apk`（82.7MB）—— ⚠️ 外传，非目标
  - `亡灵丧尸杀手41.9.apk`（472MB）—— ⚠️ 另一游戏，非目标
- 游客直下 401 需登录；老 APK 多为 armeabi-v7a（2013 原版 32 位），64 位手机一般兼容
- 可信度：中（上传者"三心二十意"为资源号，内容未验证；文件名/大小与已知魔改版本吻合）

### E. 明明游游 全解锁版（B站 BV1vVr5BNEaL）★★★☆☆（中）
- UP 评论区自补链接：`https://pan.quark.cn/s/852343e78ccb`（无提取码；stoken 已取到，标题"手机直装游戏无需模拟器（持续更新）"）
- 大型游戏合集文件夹（按字母前缀分类，50+ 项/页），亡灵杀手具体位置需翻页定位（列表按 fid 排序非名称）；游客直下同样 401
- 视频标题"全解锁版"

### F. 谷雨无名小卒Y 64位国际版（B站 BV1Dn66BaEJA，8227播放）★★☆☆☆（低-中，未核实）
- "安卓版《亡灵杀手：夏侯惇》64位版 详情：https://b23.tv/dn7raJP" → 解析为 B 站opus 1162350023034273794 → 实为"最新佳作汇总合集（第二页）"动态，指向腾讯文档 `https://docs.qq.com/doc/DZkNUUndhb2NVUktr`（R星/Steam移植合集，未含明确直链）
- 描述称"64位版本是国际版，国版没有64位" —— 指 com.nhncorp.skundeadgr 国际版 64 位移植

### G. 52appleid.com iOS IPA（B站 BV1uh411q7qv，Yremp，2.3万播放）★★★☆☆（中，本机不可达）
- IPA 地址：`https://www.52appleid.com/6387.html`（BV 简介原文；UP 实机 iPhone4S / iOS 6.1.3 越狱验证）
- 本机 DNS 通但连接超时 —— **供用户浏览器打开**。疑为中文版 iOS IPA（可能对应已下架的 1.5.2）；若砸壳可重签安装

### H. archive.org HiPStore 原版 iOS IPA ★★★★★（高，已下载验证）
- 条目：`https://archive.org/details/undead-slayer-v-1.0.1-hi-pstore`
- 文件：`Undead Slayer-v1.0.1-HiPStore.ipa`（42,533,432 B 标称；实下 42,397,696 B，unzip -t 完整性 OK）
- **已下载至 `/data/ipa/undead-slayer-v1.0.1-HiPStore.ipa` 并验证**：
  - `Payload/skundeadgr.app/`，bundle id **`com.nhncorp.skundeadgr`**（国际版身份，非中文版 skundeadck）
  - **砸壳确认**：`_HiPStore` 标记 "Undead Slayer (1.0.1) Cracked by HiPStore using Clutch 1.2.4"；LC_ENCRYPTION_INFO cmdsize=16（cryptid 字段被 Clutch 剥离，标准 20）；__TEXT 熵 4.14（非加密 ~8.0）；objc 段名/字符串可读；尾部填充全零
  - **armv7 32 位** Mach-O（cputype 12/cpusubtype 9），MinimumOS 4.3，NHN Corp.，2012-12/2013-01
  - **Unity Mono 版**（Data/Managed/Assembly-CSharp.dll 827KB 等）→ 可 ILSpy/dnSpy 反编译
  - ⚠️ 注意：这是**国际版 v1.0.1**，不是中文版 1.5.2；32 位 → 只能装 iOS ≤10 设备（iPhone 5s 及更早）或越狱机
- 同站 `decrypt-download-com.undeadslayer.athree.epl.as`（Offline Action v3.51.2/3.53.10/3.55.8 砸壳）= ⚠️ Enigma 离线动作，**排除**
- 同站 `3-kingdoms-td-v-1-3-1-1` 含同一 HiPStore Undead Slayer IPA（备份源）

### I. kafuzhi/undead-slayer-xiahoudun-decompiled（GitHub）★★★★★（高，源码级）
- `https://github.com/kafuzhi/undead-slayer-xiahoudun-decompiled`（已克隆至 /tmp/kafuzhi_us，222MB）
- **中文版 v3.5.0 APK 完整 apktool 反编译**：包名 com.nhncorp.skundeadck，versionCode 36，Unity 4.5.4f1，armeabi-v7a，minSDK 10
- 内容：338 个反编译 C# 脚本（Cha_Control/Cha_Skill/Cha_Weapon/AI_Boss01 等）+ 全部资源（assets/textures/audio/models）+ 原始 lib + AndroidManifest + apktool.yml
- 非安装包，但 = 国版 v3.5.0 完整源码 → **iOS 移植/魔改验证的最佳素材**（也是 D 项"内购3.5.0.apk"的底包）

### J. 其他记录（非 APK/IPA 形态，仅登记）
- `chsocialcats-prog/wlss`：亡灵杀手夏侯惇 **PC Windows 版**（B站 社会の喵），release v0.1.zip 667MB（`https://github.com/chsocialcats-prog/wlss/releases/download/v0.1/v0.1.zip`）。"wlss"命名与 z-hanzhe 存档格式 wlss-save 同社区渊源
- `z23cc/undead-slayer-arm64` / `z23cc/undead-slayer-macos`：Unity 6 (6000.6.12f1) 源码移植（arm64 16KB-aligned / macOS Metal），无预编译 release —— 疑与 z-hanzhe 同源生态
- `lff2116788383/UndeadSlayerRemastered`：DSEngine (C++20+.NET8) 复刻方案文档 + 3095 提取素材（含 277 反编译 .cs），非安装包
- BV173W26RE6U：PSV 掌机修改版 VPK（本地发货修复充值/礼包、字体重叠修复）—— 形态 VPK，链接需"三连私信"
- `tongtzeho/AppCrawler` url_list（xiaomi/lenovo/appchina/yingyongbao）：skundeadck 国内商店原始 URL 清单（原版 APK 考古线索）
- 无关排除：mekain80/UndeadSlayer（韩国学生 2D 项目）、Cliford15/Undead-Slayer-Extreme（Godot 素材库）、Tls123ai/UndeadSlayer（Next.js 网页游戏）、Gul077/Undead-Slayer（VR 项目）

---

## 三、已下载到 /data/ipa/ 的文件

| 文件 | 大小 | 验证 |
|---|---|---|
| `/data/ipa/undead-slayer-v1.0.1-HiPStore.ipa` | 42,397,696 B | ✅ zip 完整（unzip -t No errors）；✅ 砸壳（Clutch 1.2.4，cryptid 剥离，熵 4.14）；com.nhncorp.skundeadgr v1.0.1，armv7，Unity Mono，NHN |

未获得：蓝奏 v3.3.0.21 APK（ajax.php SignError，浏览器可下）；夸克各 APK（游客 401 需登录）。
另有此前已下载并本次完成验证的 `/data/ios-build/undead-slayer.apk`（z-hanzhe v3.3.0.5，见第一节）。

---

## 四、"拿到手就可以用"还差哪步

### Android（APK）
1. **z-hanzhe v3.3.0.5**（/data/ios-build/undead-slayer.apk）：✅ 到手即可装 —— arm64、minSdk 23、debug 签名（无签名冲突风险；若装过原版先卸载）。免 root 即玩（免费内购+完美存档已内置）。
2. **v3.3.0.21（作者最新）**：浏览器打开蓝奏 `hanzhe.lanzouw.com/b02aa2hdmd`（码 8ink）下载即可；或夸克 `f20c03864bb5`（码 MNLq）登录转存。
3. **经典老魔改（内购3.5.0 / 初始50级 / 初始199级）**：夸克 `4f7718550bef` 需夸克 App 登录转存→下载；2013 原版为 32 位 armeabi-v7a，现代 64 位手机基本兼容（纯 64 位系统需确认）。
4. 原版国服 APK（考古/对照）：tongtzeho/AppCrawler url_list 里的国内商店直链（未验证存活）。

### iOS（IPA）
1. **HiPStore IPA（已到手）**：✅ 砸壳完成 → 重签即可装（AltStore/Sideloadly/TrollStore/越狱直装）。**限制：armv7 32 位 → 仅 iOS ≤10 设备（iPhone 5s/5c 及更早）或已越狱旧机型**；且为国际版 v1.0.1（非中文版 1.5.2）。
2. **中文版 iOS IPA**：52appleid.com/6387.html 待用户浏览器取回；若砸壳，同上重签（1.5.2 若为 32 位同样受 iOS ≤10 限制）。
3. **现代 iOS 设备（64 位, iOS 11+）**：无现成 64 位 IPA → 需移植：
   - 路线 a：z-hanzhe 的 Unity 2022 工程（其 release 即产物；源码生态见 z23cc/undead-slayer-arm64 Unity 6 工程）→ 交叉编译 iOS arm64；
   - 路线 b：kafuzhi 反编译源码（v3.5.0 国版完整 C#）→ 用 Unity 4.x/现代 Unity 重建 iOS target；
   - 路线 c：lff2116788383 的 DSEngine 复刻方案（自带提取素材）。
   - 本环境 /data/ios-build/ 已有 build_ipa.sh / ios-wrapper / ldid 等移植脚手架，可直接复用。

### 风险/备注
- 所有第三方魔改 APK（D/E/F 项）未逐包反编译验证，安装前建议 aapt/apktool 快查（签名、权限、是否有额外 SDK）；z-hanzhe 系（A/B 项）证据链完整，可信度最高。
- 夸克/百度分享均"持续更新"型资源号，链接时效不保证；蓝奏为作者本人维护，时效最好。
- B 站动态接口（polymer feed/space）对无登录态请求持续 412，阳光的酥皮置顶动态需登录态浏览器获取。