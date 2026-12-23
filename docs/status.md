# 功能状态核对

> 核对环境：macOS Tahoe 26.7.4（25G429），OpenCore 1.0.8，SMBIOS `MacBookPro16,1`，WhateverXe 0.9.0-s0ix + 利用率上报（`6d4e31d5` 二进制，2026-12-25 全盘重装后验收；睡眠结论按 2026-12-26 T0–T4 更新）

## ✅ 正常

| 项目 | 证据 / 说明 |
|---|---|
| CPU 12 核 16 线程 | 全核心可用（CpuTopologyRebuild 2.0.2；`hw.physicalcpu=4 / hw.logicalcpu=16 / hw.physicalcpu_max=12`） |
| 内存 16 GB | 正常识别（8×2 GB SK Hynix 5200 MHz） |
| 核显 Metal 2 | 动态显存 **1536 MB**（WhateverXe 0.9.0-utilization `6d4e31d5` + WhateverXe Graphics 0.4.6；`IntelAccelerator` 存在） |
| GPU 利用率 | ✅ 可读：`ioreg -lw0 -r -c IntelAccelerator` 能取到 `Device Utilization %`（实测 80 / 91 跳动），Stats 3.1.4 出数。**需 EFI 内为 `6d4e31d5` 二进制**（旧版 `2f12a73b` 不含上报）；`-disablegfxfirmware` 仍是加速必需，二者不冲突 |
| 内屏 2880×1800 OLED @90Hz | 使用 1680×1050 HiDPI 档；亮度滑块与亮度键可用 |
| **登录界面默认壁纸** | **绿条已修复**：LoginWP 4:2:0 只读镜像 + LaunchDaemon，冷启动无绿带/横条/偏蓝；素材用 `scripts/make-loginwp-assets.sh` 本地生成（[说明](login-greenbar.md)） |
| 扬声器 / 3.5mm 耳麦 | VoodooHDA_BL（CX11880）；耳机麦已修（ADC19→nid25 补丁）；**重启后静音无效已修复**（自编译 mute fix：输入引擎不再改写输出 DAC nid16 amp，静音时音量恢复保持 PCM=0；复测静音 0.0018 / 取消静音 0.51） |
| 内置麦克风 | TGLDmic（需装 HAL 插件），`TGLDmicPhase=4 / BootResult=OK FW_READY`，峰值 -16 ~ -12 dBFS |
| Wi-Fi AX211 | ForbiddenItlwm 0.8.0 + `itlwm_he=1`：PHY 显示 **802.11ax**（MCS11@160MHz≈2402Mbit），5GHz 可用（无 6GHz） |
| 蓝牙 / AirDrop / 自动解锁 | IntelBluetoothFirmware + BlueToolFixup + BTLEAdvFixup，双向实测通过（awdl0/llw0 正常） |
| 触控板 | 手势、点击、双指滚动正常（**GPIO 中断模式**，`gpioIRQ=8 / gpioPin=8` + 自编译 VoodooGPIO + VoodooI2CHID 补丁，见 [说明](touchpad-i2c-polling.md)） |
| 触摸屏 | **可用且支持手势**：VoodooI2CHID 轮询模式（TPL1 无中断资源 + `force-polling`）；2026-12-22 多轮热重启未再复现旧的 I2C 锁死，观察中 |
| 键盘 / 键盘背光 | VoodooPS2Controller 2.3.7；背光可调（Fn 键生效，无 OSD） |
| 快捷键 | `SSDT-TM2117-HOTKEY.aml`（WMI F6/F7/F8/F9 → PS2 扩展码）+ VoodooPS2Keyboard `Custom ADB Map`（e076/e070/e072/e073/e037）+ 统一守护 `com.tm2117.hotkeys`（`keymap.json`）：小爱键 104→Siri、F6 105→显示器设置、F7 79→区域截图、F8 64→任务视图、F9 106→系统设置、F11 80→全屏截图；Fn+F7 为普通 F7(98) 不绑定，F12 无任何事件不可映射（`scripts/install-hotkeys.sh`） |
| 摄像头 / USB | UVC 原生，FaceTime 可用；USBToolBox + UTBMap 定制端口 |
| 睡眠 / 唤醒（功能） | S0ixStandby + DeepIdleInputWake + SSDT-DEEPIDLE/PEPFWD/LIDWAKE；Software/Clamshell Sleep→Wake from Deep Idle 正常，四种唤醒源（开盖/电源键/内置键盘/触控板+USB 键鼠）可用；WEX S0ix 就绪属性全 Yes。**功能通 ≠ 省电**：真 S0ix 进不去，已改用 S4 兜底（AC/电池统一，见本表下一行）；另 12-26 T0b 熄屏场景出现 WindowServer 看门狗挂死（`IGAccelDisplayPipe` 停摆，与上游 #252 机制高度同构），建议电池下 `displaysleep=0` 或直接走 S4 |
| CPU 温度 | SMCProcessor + `lilucpu=16`，可读 TC0D~TC9C |
| NVMe | NVMeFix 电源管理，TRIM 正常 |
| 摄像头、亮度键、电池充放电 | 正常（电池读数修补见下方 ⚠️ 项） |

## ⚠️ 部分可用 / 待处理

| 项目 | 缺陷 / 说明 |
|---|---|
| **睡眠耗电** | **已落地兜底（2026-12-26）**：AC 与电池统一 `hibernatemode 25, standby 1`，合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠**四条路径均走 S4**，无黑屏挂死；唤醒按一下电源键 → 锁屏输密码 → 十几秒恢复（开盖不亮）。95 min 19 s 长时合盖无任何 Wake/DarkWake/Deep Idle，9328 → 9304 mAh（**−0.26%**，折合约 **0.16%/h、约 0.12 W**）；12-23 干净基线 9.4 min −4 raw 为总掉电 0.04%（折合约 0.27%/h）。真 S0ix 无现成解：CPU 侧睡眠正常（P 核 C6 99.9%、E 核 C7 86.5%），但封装 C2–C10 全 0%、GT 常驻 C0、DC5/DC6 未进、SLP_S0 恒 0，根因是 macOS 缺 Intel PEP `INT33A1` 跨电源域协调。历史基线 14–17%/h（约 10–12 W），蓝牙链 −5.0%/h、触摸屏链路 −3.1%/h；已排除 Wi-Fi、音频 DSP、S0ixStandby、`cstates=0x1ff`、`s0ixfn=0x198`、`-s0ixd3/-s0ixl12/-s0ixclkpm`、GT 频率。Windows 同机对照 0.758 W / 1.05%/h（DRIPS 90.5%）、飞行 0.415 W / 0.578%/h（95.5%）。见 [睡眠专题](sleep.md)、[T0–T4 数据摘要](sleep-tests-20261226.md) 与 [排障 #14](troubleshooting.md#14-睡眠耗电异常p0) |
| 外接显示（USB-C / HDMI） | DA310 / WD25 两台 MST 扩展坞接 3 个 C 口均无画面；WEX README 明确不支持 MST 输出（Windows 接同一坞 + DELL E2420H 可双屏，坞/线/口/屏正常）。需直连 USB-C→HDMI/DP（SST）适配器或 USB-C 显示器对照 |
| 触控板 VoodooInput 竞态 | 带 dock 冷启动偶发 VoodooInput 只绑到触摸屏引擎（TPL1），触控板无反应；拔 dock 重启恢复（正常 `ioreg -lw0 \| grep -c '+-o VoodooInput '` = 2）。根因指向 VoodooI2C 2.9.1 `NativeEngine::start()` 时序竞态 |
| Wi-Fi 6E | 6GHz 无（itlwm 无 6GHz；macOS 6E 仅 Apple Silicon），国内 6GHz 未开放，实际零损失 |
| 电池读数 | 第三方电池。DSDT `BAT0._BIX` 索引 8（CycleCount）保留未知值 `0xFFFFFFFF`，VirtualSMC 截断低 16 位后显示 **65535**；且 `_BIX` 设计容量小于满充时 SMCBatteryManager `validateData` 强制交换两值。两处均为**读取逻辑问题**，非电池硬件故障；SMCBatteryManager 三处二进制补丁后为 `CycleCount=0` / `DesignCapacity=9090` / `Full Charge Capacity=9328` / Condition Normal。补丁说明见 [patched-kexts.md](patched-kexts.md)（仓库 EFI 内为未打补丁的原版二进制） |
| GPU 面板的 ANE / FPS / 内存占用 | Stats v3.1.4 的 ANE 利用率与 FPS 由 `#if arch(arm64)` 编译期裁剪且仅对 `agx` GPU 赋值，Intel 平台无数据源、EFI 补丁无法补出；内存占用/历史需对 `GPU.framework` 打等长字符串补丁（见 [patched-kexts.md](patched-kexts.md)） |

## ❌ 不可用

| 项目 | 原因 |
|---|---|
| Apple Pay / 钱包 | 无 T2 安全芯片 |
| Touch ID / 指纹 | 硬件指纹为 Goodix USB（`27C6:589A`），无 macOS 驱动 |
| 原彩显示 True Tone / 自动亮度 | 无环境光传感器（ALS） |
| 触摸屏原生支持 | macOS 无触摸屏原生框架（当前依赖 VoodooI2CHID） |

## 未实测 / 观察中

- 外接显示 SST 直连（USB-C→HDMI/DP 非 MST 适配器或 USB-C 显示器）：待硬件对照。
- Sidecar / 通用控制 / 接力：理论可行（蓝牙+网卡就绪），未逐项实测。
- 触摸屏热重启锁死：12-22 多次热重启未复现，若复发再抓 probe 日志。

## 2026-12-25 全盘重装后验收记录

macOS Tahoe 26.7.4 整盘抹掉重装后，按内置 ESP（`disk0s1`）引导逐项复核：

| 项 | 结果 |
|---|---|
| 核显 | WhateverXe Graphics 0.4.6 补装后恢复 **1536 MB / Metal 2**（未补装时为 19 MB、无 Metal） |
| GPU 利用率 | `Device Utilization %` = 80 / 91，`gartUsedBytes` 688,058,368 实时变化 |
| CPU | 12 核（`hw.physicalcpu_max=12`，CpuTopologyRebuild 2.0.2） |
| 触控板 / 触摸屏 | TPD0 GPIO 中断（`gpioIRQ=8 / gpioPin=8`）；TPL1 轮询；VoodooInput=2 |
| Wi-Fi | 802.11ax（ForbiddenItlwm 0.8.0 + `itlwm_he=1`） |
| 电池 | CycleCount=0 / DesignCapacity=9090 / Full Charge=9328 mAh / Condition Normal（补丁后） |
| ESP | 内置 ESP 引导，25 kext / 10 SSDT，`ocvalidate` 0 issue，EFI 内 0 个 `._*` |
| 登录界面 | 用户肉眼确认绿条消失（LoginWP 4:2:0 素材可复用，无需重新 `sips`） |
