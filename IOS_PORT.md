# 亡灵杀手：夏侯惇 — iOS 移植版（Unity IL2CPP 合并）

> 2026-12-12。目标：把安卓魔改包 z-hanzhe（Unity 2022.3.62f3c1 IL2CPP arm64）忠实移植成 64 位 iOS IPA（原版/砸壳包都是 32 位 armv7，iOS 11+ 跑不了）。

## 交付物
- **IPA**：`/data/ios-build/out-us/UndeadSlayer.ipa`（66MB）
- **GitHub Release**：`UndeadSlayer` 仓库 `ios-port-v1` → `UndeadSlayer_ios_port.ipa`
- 安装：Sideloadly / TrollStore / AltStore 重签自签即装（arm64，ldid 已签）

## 移植方法（无 Unity Editor，纯二进制手术）
1. **宿主框架**：archive.org `com.unicogames.gummybear.aquapark-1.6.2` 的 **Unity 2022.3.5f1** arm64 UnityFramework（il2cpp 元数据 v29，与亡灵杀手 2022.3.62f3 同 LTS 系列兼容）+ 其 launcher（arm64，LC_RPATH=@executable_path/Frameworks）。
2. **ELF→Mach-O**：`elf2dylib.py` 把 z-hanzhe 的 `libil2cpp.so`（27MB arm64）转成 Mach-O dylib——段/节逐字节复制，**159153 个 R_AARCH64_RELATIVE → LC_DYLD_INFO_ONLY rebase opcode 流**，1631 ABS64+557 JUMP_SLOT+152 GLOB_DAT → bind opcode 流（按名绑定 libSystem.B.dylib）。
3. **合并单一镜像**：`merge_unity.py` 把亡灵杀手 4 个段（平移到 delta=0x4f08000 之上，避免与宿主段碰撞；RELATIVE 存储指针同步 +delta）并入宿主 UnityFramework → 单一 image（引擎+il2cpp运行时+宿主代码+亡灵杀手代码），install name `@rpath/UnityFramework.framework/UnityFramework` 保留。
4. **组装**：`build_us_ipa.sh` → UndeadSlayer.app/{launcher, Frameworks/UnityFramework.framework/UnityFramework(103MB), Data/(933文件), Info.plist} + ldid 签名 + 打包。

## IPA 结构（已验证）
- launcher：arm64 executable，RPATH=@executable_path/Frameworks（运行时 dlopen UnityFramework）
- UnityFramework：103MB arm64 dylib（合并版）
- Data/：933 文件 = 775 哈希命名 + 38 `.resource`(FSB5) + 65 split 分片 + globalgamemanagers/level0/Managed/Metadata/global-metadata.dat(5.4MB) + boot.config

## ⚠️ 需真机验证的两点（结构完整，运行时保真待验）
1. **双运行时集成**：合并镜像内含宿主 il2cpp 运行时(副本A) + 亡灵杀手自带运行时(副本B)。引擎(宿主)用副本A，亡灵杀手代码注册进副本B。**精修路径**：亡灵杀手代码对运行时的调用是直接 BL（PC 相对，指向副本B）；因两运行时同版本，副本A函数 = 副本B函数 − 常量偏移，可把亡灵杀手代码段内指向副本B运行时地址范围的 BL 目标统一减去该偏移 → 注册进引擎所用运行时。
2. **自定义资源打包**：亡灵杀手安卓 Data/ 是非标准打包（775 哈希文件 + 38 FSB5 `.resource` + 65 分片），对照宿主 iOS 原生 Data/（9 个整 .assets、0 分片、0 哈希）——这是 z-hanzhe 重打包，游戏代码按此布局读取。已原样拷入 iOS Data/；分片是否被 iOS 运行时自动拼接、哈希文件路径（安卓 jar: vs iOS 文件系统）需真机验证。

## 工具链（可复用）
- `/data/ios-build/us_port/elf2dylib.py`（ELF→Mach-O + rebase/bind opcode）
- `/data/ios-build/us_port/merge_unity.py`（段合并 + 指针平移 + 流合并 + LC_ID_DYLIB 保留）
- `/data/ios-build/build_us_ipa.sh`（组装 + 签名 + 打包）
- 参照框架：`/data/ios-build/us_port/ref_framework/`（Unity 2022.3.5f1）+ `unity_ios_support/`（官方 2022.3.61f1 iOS Build Support 静态库+模板）