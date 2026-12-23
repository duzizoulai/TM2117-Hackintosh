# 功能状态核对

> 核对环境：macOS Tahoe 26.7.4（25G429），OpenCore 1.0.8，SMBIOS `MacBookPro16,1`，WhateverXe 0.9.0-s0ix（2026-12-23 更新）

## ✅ 正常

| 项目 | 证据 / 说明 |
|---|---|
| CPU 12 核 16 线程 | 全核心可用（CpuTopologyRebuild 2.0.2） |
| 内存 16 GB | 正常识别 |
| 核显 Metal 2 | 动态显存 1536 MB（WhateverXe 0.9.0-s0ix + Graphics 0.4.6） |
| 内屏 2880×1800 OLED @90Hz | 使用 1680×1050 HiDPI 档；亮度滑块与亮度键可用 |
| **登录界面默认壁纸** | **绿条已修复**：LoginWP 4:2:0 只读镜像 + LaunchDaemon，冷启动无绿带/横条/偏蓝（[说明](login-greenbar.md)） |
| 扬声器 / 3.5mm 耳麦 | VoodooHDA_BL（CX11880）；耳机麦已修（ADC19→nid25 补丁）；**重启后静音无效已修复**（自编译 mute fix：输入引擎不再改写输出 DAC nid16 amp，静音时音量恢复保持 PCM=0；复测静音 0.0018 / 取消静音 0.51） |
| 内置麦克风 | TGLDmic（需装 HAL 插件），`TGLDmicPhase=4 / BootResult=OK FW_READY`，峰值 -16 ~ -12 dBFS |
| Wi-Fi AX211 | ForbiddenItlwm 0.8.0 + `itlwm_he=1`：PHY 显示 802.11a/n/ac/ax，5GHz 可用（无 6GHz） |
| 蓝牙 / AirDrop / 自动解锁 | IntelBluetoothFirmware + BlueToolFixup + BTLEAdvFixup，双向实测通过（awdl0/llw0 正常） |
| 触控板 | 手势、点击、双指滚动正常（GPIO 中断模式 + 自编译 VoodooGPIO + VoodooI2CHID 补丁，见 [说明](touchpad-i2c-polling.md)） |
| 触摸屏 | **可用且支持手势**：VoodooI2CHID 轮询模式（TPL1 无中断资源 + `force-polling`）；2026-12-22 多轮热重启未再复现旧的 I2C 锁死，观察中 |
| 键盘 / 键盘背光 | VoodooPS2Controller 2.3.7；背光可调（Fn 键生效，无 OSD） |
| 快捷键 | `SSDT-TM2117-HOTKEY.aml`（WMI F6/F7/F8/F9 → PS2 扩展码）+ VoodooPS2Keyboard `Custom ADB Map`（e076/e070/e072/e073/e037）+ 统一守护 `com.tm2117.hotkeys`（`keymap.json`）：小爱键 104→Siri、F6 105→显示器设置、F7 79→区域截图、F8 64→任务视图、F9 106→系统设置、F11 80→全屏截图；Fn+F7 为普通 F7(98) 不绑定，F12 无任何事件不可映射（`scripts/install-hotkeys.sh`） |
| 摄像头 / USB | UVC 原生，FaceTime 可用；USBToolBox + UTBMap 定制端口 |
| 睡眠 / 唤醒（功能） | S0ixStandby + DeepIdleInputWake + SSDT-DEEPIDLE/PEPFWD/LIDWAKE；Software/Clamshell Sleep→Wake from Deep Idle 正常，四种唤醒源（开盖/电源键/内置键盘/触控板+USB 键鼠）可用；WEX S0ix 就绪属性全 Yes |
| CPU 温度 | SMCProcessor + `lilucpu=16`，可读 TC0D~TC9C |
| NVMe | NVMeFix 电源管理，TRIM 正常 |
| 摄像头、亮度键、电池充放电 | 正常 |

## ⚠️ 部分可用 / 待处理

| 项目 | 缺陷 / 说明 |
|---|---|
| **睡眠耗电** | **P0 未解决**：唤醒风暴已消除、功能唤醒正常，但深睡未进。轮 2 基线单次 98.1min 零 DarkWake/零 LID0 仍 **14.5%/h**；**轮 3 禁蓝牙三 kext（IntelBluetoothFirmware + BlueToolFixup + BTLEAdvFixup）整夜 8.56h 降至 9.46%/h（−35%，约 −5%/h）**，仍远高于 <4%/h 判据。已排除 AweSun / `-tgldmic` / WEX 0.9.0-s0ix 三变量；蓝牙链（Intel BT USB 活动 + BTLEAdvFixup 持续广播）是首个显著阻塞项，下一步轮 3b `-btleadvoff` 细分 → WiFi → 触摸屏 → 音频 → S0ixStandby，见 [排障 #14](troubleshooting.md#14-睡眠耗电异常p0) |
| 外接显示（USB-C / HDMI） | DA310 / WD25 两台 MST 扩展坞接 3 个 C 口均无画面；WEX README 明确不支持 MST 输出。需直连 USB-C→HDMI/DP（SST）适配器或 USB-C 显示器对照 |
| 触控板 VoodooInput 竞态 | 带 dock 冷启动偶发 VoodooInput 只绑到触摸屏引擎（TPL1），触控板无反应；拔 dock 重启恢复（正常 `ioreg -lw0 \| grep -c '+-o VoodooInput '` = 2）。根因指向 VoodooI2C 2.9.1 `NativeEngine::start()` 时序竞态 |
| Wi-Fi 6E | 6GHz 无（itlwm 无 6GHz；macOS 6E 仅 Apple Silicon），国内 6GHz 未开放，实际零损失 |
| 电池读数 | 已更换**非原装电池**，循环计数 65535（0xFFFF 溢出）导致「Service Recommended」；容量/健康读数无参考价值（9090/9328≈97.5%），充放电正常 |
| GPU 利用率 | 恒 0：`-disablegfxfirmware` 关闭 GuC 导致快照无数据；去掉该参数会导致 WEX 加速完全失效（已实测证伪并回滚），确认其为加速必需 |

## ❌ 不可用

| 项目 | 原因 |
|---|---|
| Apple Pay / 钱包 | 无 T2 安全芯片 |
| Touch ID / 指纹 | 硬件指纹为 Goodix USB，无 macOS 驱动 |
| 原彩显示 True Tone / 自动亮度 | 无环境光传感器（ALS） |
| 触摸屏原生支持 | macOS 无触摸屏原生框架（当前依赖 VoodooI2CHID） |

## 未实测 / 观察中

- 外接显示 SST 直连（USB-C→HDMI/DP 非 MST 适配器或 USB-C 显示器）：待硬件对照。
- Sidecar / 通用控制 / 接力：理论可行（蓝牙+网卡就绪），未逐项实测。
- 触摸屏热重启锁死：12-22 多次热重启未复现，若复发再抓 probe 日志。
