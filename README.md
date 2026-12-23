# 小米 Book Pro 14 2022（TM2117）黑苹果 · macOS Tahoe 26

在 **Xiaomi Book Pro 14 2022（TM2117 / i5-1240P / 16G / 三星 2880×1800 OLED）** 上运行 macOS Tahoe 26 的完整适配记录。仓库提供可直接使用的 OpenCore EFI（**三码已清空**）、ACPI 源码、驱动补丁、运维脚本与排障文档。

> **English** — A working OpenCore 1.0.8 EFI and adaptation notes for macOS Tahoe 26 on the Xiaomi Book Pro 14 2022 (TM2117: i5-1240P, Iris Xe `8086:46A6`, Samsung SDC416A OLED, AX211, KIOXIA KBG50ZNV512G). SMBIOS identifiers are intentionally blanked — generate your own before booting. Not affiliated with Xiaomi or Apple.

> 状态更新：**2026-12-26**（WhateverXe 0.9.0-s0ix + GPU 利用率上报，合并版核显驱动；12-25 全盘重装 macOS Tahoe 26.7.4 后按内置 ESP 引导全量验收通过；登录界面绿条已修复；VoodooHDA 静音修复；F6~F11 热键与 SSDT 注入；睡眠耗电已定案——AC/电池统一 S4 兜底，95 min 实测 −0.26%（约 0.16%/h），真 S0ix 无现成解）

## 支持状态

| 部件 | 状态 | 方案 |
|---|---|---|
| 核显 Iris Xe `8086:46A6` | ✅ Metal 2 | WhateverXe **0.9.0-s0ix + 利用率上报**（S0ix 分支 + 三星 OLED 合并补丁）+ WhateverXe Graphics 0.4.6 + AMFIAnchor |
| 内屏 SDC416A（2880×1800 OLED @90Hz） | ✅ | 见 [WhateverXe OLED 补丁](docs/whateverxe-oled.md) |
| **登录界面默认壁纸** | ✅ 已修复 | HEVC 4:2:0 只读镜像（LoginWP + LaunchDaemon），素材用 `scripts/make-loginwp-assets.sh` 本地生成，说明见 [绿条根因与修复](docs/login-greenbar.md)；临时可用自动登录规避 |
| 睡眠 / 唤醒 | ✅ 四种唤醒源全通 | S0ixStandby + DeepIdleInputWake + SSDT-DEEPIDLE/PEPFWD/LIDWAKE + Cpuid1Data；`-wex-*`/`-s0ix*` |
| **睡眠耗电** | ✅ 已兜底（S4） | AC 与电池统一 `hibernatemode 25, standby 1`，合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠**四条路径均走 S4**，95 min 实测 −0.26%（约 **0.16%/h**）；唤醒按一下电源键 → 锁屏输密码 → 十几秒恢复（开盖不亮）。真 S0ix 无现成解（封装 C2–C10 全 0%、GT 常驻 C0、SLP_S0 恒 0，缺 PEP `INT33A1`）；历史基线 14–17%/h（约 10–12 W），蓝牙链 −5.0、触摸屏链 −3.1；见 [睡眠专题](docs/sleep.md) |
| 触控板 GXT7863 | ✅ 手势正常 | GPIO 中断（SSDT-TM2117-TPD0-GPIO + 自编译 VoodooGPIO TigerLakeLP）+ VoodooI2C/VoodooI2CHID 补丁，见 [说明](docs/touchpad-i2c-polling.md)、[补丁总表](docs/patched-kexts.md) |
| 触摸屏 GXTP7936 | ✅ 支持手势 | VoodooI2CHID 轮询模式（`force-polling`）；12-22 多轮热重启未再复现旧的锁死，观察中 |
| 键盘 | ✅ | VoodooPS2Controller 2.3.7（Custom ADB Map 承载热键扫描码） |
| 快捷键（F6~F11 / 小爱键） | ✅（可选） | `SSDT-TM2117-HOTKEY` + VoodooPS2 Custom ADB Map + `scripts/install-hotkeys.sh`：小爱键→Siri、F6→显示器设置、F7→区域截图、F8→任务视图、F9→系统设置、F11→全屏截图；F12 无键盘事件不可映射（需授予输入监控+辅助功能+屏幕录制） |
| 扬声器（CX11880） | ✅ | VoodooHDA_BL 3.7.1 + 本仓库 **静音修复补丁**（重启后静音不再被音量恢复覆盖） |
| **内置麦克风（Intel SST DMIC）** | ✅（需装 HAL 插件） | [TGLDmic](docs/internal-mic.md) |
| Wi-Fi AX211 | ⚠️ 无 6GHz | ForbiddenItlwm 0.8.0 + `itlwm_he=1`：PHY 显示 802.11a/n/ac/ax，5GHz 可用；itlwm 无 6GHz，macOS 6E 仅 Apple Silicon |
| 蓝牙 / AirDrop / 自动解锁 | ✅ | IntelBluetoothFirmware + BlueToolFixup + BTLEAdvFixup（`-btleadv`） |
| 外接显示（USB-C / HDMI） | ⚠️ 待验证 | DA310 / WD25 两台 **MST 扩展坞**均无画面，WhateverXe 明确不支持 MST 输出；需直连 USB-C→HDMI/DP（SST）适配器或 USB-C 显示器对照 |
| 摄像头、USB、NVMe、亮度键、电池 | ✅ | UVC / USBToolBox+UTBMap / NVMeFix / BrightnessKeys / SMCBatteryManager |
| 键盘背光 | ✅ 可调节 | Fn 快捷键生效；未启用 EC，调节时无屏幕 OSD 提示 |
| GPU 利用率 | ✅（需 `6d4e31d5` 二进制版 WhateverXe） | EFI 内 WhateverXe 为 `6d4e31d5`（含 `Device Utilization %` 上报），`ioreg` 与 Stats 均可读；`-disablegfxfirmware` 仍是加速必需，旧版 `2f12a73b` 无利用率上报 |
| Apple Pay / Touch ID / 原彩显示 / 指纹 | ❌ | 无 T2 / 无 ALS / 无指纹驱动 |

逐项证据与细节见 [docs/status.md](docs/status.md)。

## 快速开始

> 仅适用于同型号（TM2117）或硬件高度一致的机器。其他机型不要直接套用。

1. **生成你自己的 SMBIOS 三码**：本仓库 `EFI/OC/config.plist` 中 `MLB` / `SystemSerialNumber` / `SystemUUID` / `ROM` 已清空。用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 按机型 `MacBookPro16,1` 生成后填入 `PlatformInfo → Generic`。留空时 OpenCore 只能生成不可用于 iCloud/iMessage 的临时身份。
2. **制作安装 U 盘**：用 Apple 官方安装器（`softwareupdate --fetch-full-installer` 或 App Store 下载）配合 `createinstallmedia` 制盘，然后把本仓库 `EFI/` 整个替换 U 盘 ESP 内的 EFI 分区；再用 `EFI-install/config.plist` 覆盖 U 盘 ESP 的 `EFI/OC/config.plist` 得到安装期配置（带 `-v` 与 panic 停屏），系统稳定后换回 `EFI/OC/config.plist`。
3. **BIOS**：关闭 Secure Boot（本机 BIOS 中 VT-d、Fast Boot、存储模式均无对应设置项，无法调整；详见 [安装指南](docs/install.md)）。
4. **把 EFI 拷进内置硬盘 ESP**（必做，否则拔 U 盘无法启动）：安装完成后按 F12 从 U 盘进入 macOS，`diskutil mount disk0s1` 挂载内置 ESP，删除旧 `EFI`、拷入同一份 `EFI/`、清 `._*` 残留，`ocvalidate` 校验 0 issue。U 盘的 EFI 保留作兜底，不要动。
5. **首次进桌面必须补装 WhateverXe Graphics 0.4.6**：EFI 里的 `WhateverXe.kext` 只是引导期插件，核显加速依赖 pkg 装进 `/Library/Extensions` 的系统扩展。只放 EFI 不装 pkg 时「关于本机」只显示 **19 MB / 无 Metal**、桌面全程卡顿。pkg 约 95 MB，本仓库不分发，从 [上游 Releases](https://github.com/b00t0x/WhateverXe-Graphics/releases) 下载后 `sudo installer -pkg WhateverXe-Graphics-0.4.6.pkg -target /` 并重启，恢复 1536 MB / Metal 2。
6. **可选增强**：安装内置麦克风 HAL 插件（`tools/TGLDmic-HAL/`）；登录界面绿条可先运行 `bash scripts/make-loginwp-assets.sh` 生成 4:2:0 素材，再按 [login-greenbar](docs/login-greenbar.md) 部署（或先开启自动登录规避）；运行 `scripts/install-hotkeys.sh` 启用 F6~F11 / 小爱键热键。

完整步骤：[docs/install.md](docs/install.md)；整盘重装的可独立照做版本：[docs/reinstall.md](docs/reinstall.md)。

## 目录结构

```
EFI/                    可直接使用的 OpenCore 1.0.8 EFI（25 个 kext、90 个文件，三码已清空）
ACPI/                   自制 SSDT 源码（.dsl）：EC/USBX、PNLF、TPL1、TPD0-GPIO、LIDWAKE、HOTKEY
EFI-install/            安装期配置：仅 1 份 config.plist（比日常版多 `-v` 与 panic 停屏等 6 处差异）
patches/whateverxe-0.9.0-s0ix.patch  WhateverXe 0.9.0 + jkbuha S0ix + 三星 OLED 合并补丁（patch -p1）
patches/voodoohda-mute-fix/          VoodooHDA_BL 3.7.1 静音修复源码补丁（VoodooHDAEngine.cpp/.h）
patches/samsung-oled.patch           WhateverXe 0.8.7 三星 OLED 补丁（历史版）
scripts/                运维与调试脚本：LoginWP 绿条修复、登录壁纸素材生成（make-loginwp-assets.sh，从系统壁纸生成 4:2:0 版本）、热键守护、睡眠恢复、WEX 回滚/状态检查等
tools/TGLDmic-HAL/      内置麦克风 Core Audio HAL 插件、pkg 安装器与脚本
tools/Get-HardwareProfile.ps1  Windows 端硬件信息采集脚本（历史采集，单系统后无需运行）
tools/dmg2raw.py        .dmg(UDIF) 转 raw 镜像脚本（LZFSE/zlib/bzip2）
docs/                   硬件清单、状态、安装、全盘重装、排障、睡眠专题、补丁总表、绿条修复、OLED 补丁、触控板、致谢
```

## 关键组件版本

| 组件 | 版本 | 组件 | 版本 |
|---|---|---|---|
| OpenCore | 1.0.8 | WhateverXe | **0.9.0-utilization（`6d4e31d5` 二进制）** |
| WhateverXe Graphics | 0.4.6 | AMFIAnchor | 0.1.2 |
| Lilu | 1.7.2 | VirtualSMC | 1.3.8 |
| VoodooI2C | 2.9.1 + 自编译 VoodooGPIO | VoodooI2CHID | 2.9.1（2 处补丁） |
| VoodooPS2Controller | 2.3.7 | VoodooHDA_BL | 3.7.1-alpha（mute fix） |
| TGLDmic | 0.6.0 | ForbiddenItlwm | 0.8.0 |
| BTLEAdvFixup | 0.9.14 | IntelBluetoothFirmware | 2.5.4 |
| BlueToolFixup | 2.7.2 | S0ixStandby | 0.10.11 |
| DeepIdleInputWake | 1.1.1 | NVMeFix | 1.1.3 |
| RestrictEvents | 1.1.6 | BrightnessKeys | 1.0.3 |
| USBToolBox | 1.2.0 | CpuTopologyRebuild | 2.0.2 |

## 当前 boot-args

```
-allow3d -disablegfxfirmware -igfxdvmt msgbuf=1048576 -ibtcompatbeta lilucpu=16
-wex-d13-dc9-pwroff -wex-s0-csb-resync -s0ixwifipm -s0ixpwrbtnwake -s0ixecwake
-btleadv -tgldmic itlwm_he=1
```

| 参数 | 作用 |
|---|---|
| `-allow3d -disablegfxfirmware -igfxdvmt` | WhateverXe 核显加速；`-disablegfxfirmware` 关闭 GuC（不可去掉，否则加速失效） |
| `-wex-d13-dc9-pwroff -wex-s0-csb-resync` | WhateverXe 三星 OLED / Display13 Deep Idle 电源链路 |
| `-s0ix*` | S0ix 睡眠唤醒链路（S0ixStandby） |
| `-ibtcompatbeta -btleadv` | Intel 蓝牙 AirDrop / 低功耗广播兼容 |
| `-tgldmic` | 内置麦克风 TGLDmic 驱动开关 |
| `itlwm_he=1` | ForbiddenItlwm 开启 HE PHY（显示 802.11ax 物理模式） |
| `lilucpu=16` | SMCProcessor 识别 CPU 温度键 |
| `msgbuf=1048576` | 加大内核日志缓冲 |

## 已知问题（摘要）

- **睡眠耗电（已定案，S4 兜底）**：AC 与电池统一 `hibernatemode 25, standby 1`，合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠四条路径均走 S4，无黑屏挂死；唤醒按一下电源键 → 锁屏输密码 → 十几秒恢复，开盖不亮。12-23 干净基线 9.4 min −4 raw（**总掉电 0.04%**，折合约 0.27%/h）；10:05–11:41 长时合盖 **95 min 19 s** 无任何 Wake/DarkWake/Deep Idle，9328 → 9304 mAh（−24 mAh / **−0.26%**，含开机后约 2 min 负载与满充附近 gauge 漂移），折合约 **0.16%/h、约 0.12 W**，`kern.boottime` 更新、`sleepimage` 重建、`ShutdownCause 5` 完整。真 S0ix 无现成解：CPU 侧睡眠正常（P 核 C6 99.9%、E 核 C7 86.5%），但封装 C2–C10 全 0%、GT 常驻 C0、DC5/DC6 未进、SLP_S0 恒 0，根因是 macOS 缺 Intel PEP `INT33A1` 与显示电源井释放。历史 14–17%/h（约 10–12 W），蓝牙链 −5.0%/h、触摸屏链 −3.1%/h；Wi-Fi、音频 DSP、S0ixStandby、`cstates=0x1ff`、`s0ixfn=0x198`、`-s0ixd3/-s0ixl12/-s0ixclkpm` 均已排除。Windows 同机对照 0.758 W / 1.05%/h（DRIPS 90.5%）、飞行 0.415 W / 0.578%/h（95.5%）。详见 [睡眠专题](docs/sleep.md)、[T0–T4 数据摘要](docs/sleep-tests-20261226.md) 与 [排障 #14](docs/troubleshooting.md#14-睡眠耗电异常p0)。
- **冷启动登录界面绿条**：已定位为 HEVC 4:4:4 在本机 Metal/CoreImage 路径下采样错误，提供 LoginWP 4:2:0 镜像方案（[docs/login-greenbar.md](docs/login-greenbar.md)）。
- **外接显示**：MST 扩展坞不受 WhateverXe 支持；待 SST 直连适配器/显示器对照。
- **触控板 VoodooInput 竞态**：带 dock 冷启动偶发触控板失灵，拔 dock 重启恢复。
- **电池读数**：本机为第三方电池，DSDT `_BIX` 的循环计数字段是未知值（`0xFFFFFFFF`），驱动截断后显示 65535、设计与满充容量被强制交换；需按 [补丁总表](docs/patched-kexts.md) 自行打 SMCBatteryManager 三处补丁，非电池硬件故障。
- **Wi-Fi 无 6GHz**：itlwm 类驱动限制；5GHz 可用。
- **键盘背光无 OSD 提示**：未启用 EC 驱动，功能可用。
- **GPU 利用率上报依赖二进制版 WEX**：仓库 EFI 内的 WhateverXe `6d4e31d5` 含利用率上报，但本项目无其源码（源码版止于 `2f12a73b`，不含利用率）；上游正式版 0.9.0 二进制不提供该上报，无法从源码重建。

完整排障与经验教训见 [docs/troubleshooting.md](docs/troubleshooting.md)；全部二进制补丁的对象、版本与验证方法见 [docs/patched-kexts.md](docs/patched-kexts.md)。

## 免责声明

- 本项目仅供同型号设备用户研究、学习与自行构建。**不提供、不分发任何 Apple 安装镜像或系统文件。**
- 黑苹果违反 Apple 最终用户许可协议；将 macOS 用于日常主力机存在数据与稳定性风险，请自行评估并做好备份。
- 仓库内第三方 kext 二进制均来自各自开源项目，版权与许可归原作者所有（见 [docs/credits.md](docs/credits.md)）。若你是作者并希望调整分发方式，请提 Issue。

## 许可

本仓库自制的配置、ACPI、补丁、脚本与文档以 **BSD-3-Clause** 发布，见 [LICENSE](LICENSE)。
