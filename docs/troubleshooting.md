# 已知问题与排障

本机踩过的坑按现象归类。命令均在本机 macOS 上执行。

## 1. 冷启动首次登录界面竖向绿条

**现象**：冷启动进入登录界面（用户选择/输密码界面）时，屏幕水平正中出现一条贯穿全高的绿色竖条（约 214px 宽，内部 53.33px 周期横条），整屏偏蓝，底部有黄色横条；登录进桌面后立即消失；锁屏解锁不出现；安全模式不出现。

**根因**：登录界面默认壁纸 `/System/Library/Wallpapers/.default/DefaultAerial.heic` 是 **HEVC 4:4:4**（`hvcC chroma_format=3`）。本机（Iris Xe `8086:46A6` + WhateverXe）在 CoreImage + Metal(GPU) 路径渲染 4:4:4 双平面 YUV 时色度采样错误；软件渲染、ImageIO 解码、4:2:0 / BGRA / JPEG / PNG 均正常。

**修复（已实测）**：把登录默认壁纸替换为同画面的 4:2:0 HEIC 只读镜像（APFS 卷 `LoginWP` + `/etc/fstab` `noauto` + LaunchDaemon 开机挂载到 `/System/Library/Wallpapers/.default`）。仓库 `scripts/` 提供 `install-loginwp.sh` / `fix-loginwp.sh` / `uninstall-loginwp.sh`。

**临时规避**：开启自动登录（系统设置 → 用户与群组 → 自动登录），开机直接进桌面。

完整根因、像素指纹、踩坑与上游 issue 要点见 [login-greenbar.md](login-greenbar.md)。

## 2. 睡眠唤醒黑屏 / 无法唤醒

**现状**：已解决，四种唤醒源全通（开盖、电源键、内置键盘、触控板 + USB 键鼠）；WhateverXe 0.9.0-s0ix 下 Software Sleep 与 Clamshell Sleep 均正常进入 Wake from Deep Idle。

方案链路：

| 环节 | 内容 |
|---|---|
| kext | S0ixStandby 0.10.11 + DeepIdleInputWake 1.1.1 |
| ACPI | SSDT-DEEPIDLE、SSDT-PEPFWD、SSDT-LIDWAKE（LID0 `_PRW` → EC GPE 0x6e）、SSDT-PLUG-ALT |
| boot-args | `-wex-d13-dc9-pwroff -wex-s0-csb-resync -s0ixwifipm -s0ixpwrbtnwake -s0ixecwake` |
| CPUID | `Cpuid1Data` 伪装 Ice Lake（`e5060700`），配合 S0ix 路径 |

排查顺序：① `pmset -g` 看睡眠状态与唤醒原因；② `log show --last 10m --predicate 'eventMessage CONTAINS "Wake"'` 看唤醒源；③ 确认上述 SSDT 均在 `OC/ACPI` 且 config 中已启用；④ `scripts/wex090-s0ix-status.sh` 检查 WEX S0ix 就绪属性。

> 注意：睡眠**功能**正常不代表省电。目前仍有深睡未进、待机 ≈14.5%/h 的 P0 问题，见 [第 14 节](#14-睡眠耗电异常p0)。

## 3. 触控板无输入 / 光标漂移 / 瞬移

**现象 A：驱动加载了但完全无输入** —— 本机 DSDT 中触控板 `_CRS` 带一条实际未接通的 APIC 中断（pin 0x20），VoodooI2C 会误判为"可用中断"而永不进入轮询。

**现象 B：光标准星乱跳** —— 轮询间隔（2ms）小于设备报告周期（8ms）导致读到半帧；I2C 读失败时未初始化缓冲被当作有效报告注入。

**解决**：本机最终用「SSDT 新增 GpioInt 中断映射（源码 `ACPI/SSDT-TM2117-TPD0-GPIO.dsl`）+ 自编译 VoodooGPIO（TigerLakeLP）+ VoodooI2CHID 两处二进制补丁」解决；若 GPIO 路线无效，可回退到对 VoodooI2C 打二进制补丁强制轮询。两种路线的完整细节见 [touchpad-i2c-polling.md](touchpad-i2c-polling.md)。
升级驱动版本后补丁偏移会变，需按该文档重新定位。

> 带扩展坞冷启动时可能出现 VoodooInput 只绑定触摸屏引擎导致触控板失灵，见 [第 16 节](#16-触控板-voodooinput-竞态带-dock-冷启动)。

## 4. 内置麦克风无设备 / 无声

按顺序检查：

1. `ioreg -r -c TGLDmic -d 1 -w0 | grep TGLDmicPhase` → 应为 `4` 且 `BootResult = "OK FW_READY"`；不是则查 boot-arg `-tgldmic` 与 Kernel Add 中 TGLDmic 是否在列。
2. 系统里没有 "Internal Microphone (TGLDmic)" → **HAL 插件装错位置**。必须装到系统级 `/Library/Audio/Plug-Ins/HAL/`，用户级 `~/Library/...` 不会被 coreaudiod 扫描。用 pkg 安装器（走 installd 服务）最稳。
3. 装完后 `sudo killall coreaudiod`。
4. 仍无声：确认输入设备是否被选为默认输入；TGLDmic 与 VoodooHDA 可共存（扬声器/耳麦走 VoodooHDA）。

详见 [internal-mic.md](internal-mic.md)。

## 5. 电池读数异常（非原装电池）

本机已更换**非原装电池**，因此容量、循环计数（显示 65535，0xFFFF 溢出）、健康度（「Service Recommended」）等读数均不可参考——这不是 SMCBatteryManager 的 bug，是电池本身 BMS 数据不被正确解析。充放电、电量显示本身正常，无需处理。掉电判据一律用 `AppleRawCurrentCapacity` 差值，不信 `Charge:xx%` 陈旧读数。

## 6. CPU 温度读不到

SMCProcessor 需要 CPU 设备名匹配；本机需 boot-arg `lilucpu=16` 才能暴露 SMC 温度键（TC0D~TC9C）。加上后用 Stats 或 `smc` 工具验证。

## 7. 分不清麦克风是哪一个（VoodooHDA 节点）

用 VoodooHDA 自带的 `getdump` 工具 dump 节点图：

- 本机 CX11880 的输入 pin：nid 24（`0x40f001f0` 未连接）、nid 25（外接耳麦 Jack，已修 ADC19→nid25 补丁）、nid 26（未连接）。
- 内置麦不在 CX11880 上，在 Intel SST DMIC（AE20），因此改 NodesToPatch 无法救活内置麦——应改用 TGLDmic。

**坑**：VoodooHDA 的 `NodesToPatch` 里 `Config` 字段必须是**十六进制字符串**（如 `"0x90a70120"`），写成 integer 会解析失败并把 pin 配置写坏，导致所有麦克风消失。

## 8. 睡眠/唤醒相关的其它现象

- 只有显示器睡眠（displaysleep）正常，系统睡眠曾黑屏 → 已由 S0ixStandby 解决；若又出现，先确认没有其它工具（如 `pmset disablesleep`）冲突。
- 合盖唤醒依赖 SSDT-LIDWAKE 改写 LID0 `_PRW`，缺失则合盖能睡不能醒。
- `lidwake=0` 可屏蔽盖子 LID0 唤醒（消除霍尔抖动引起的伪唤醒循环），副作用是开盖不自动唤醒，需按电源键；测试完记得 `pmset -a lidwake 1` 恢复。

## 9. 触摸屏状态与热重启

触摸屏 GXTP7936 **可用且支持手势**，走 VoodooI2CHID 轮询（TPL1 `_CRS` 无中断资源，config 中对 I2C1 设了 `force-polling`）。驱动依赖 VoodooI2CHID 的补丁 3/4（见 [touchpad-i2c-polling.md](touchpad-i2c-polling.md)），移除补丁会导致触摸屏也失效。

- 热重启锁死（旧问题）：2026-12-22 多次热重启未再复现，当前降级为「观察中」；若复发再抓 probe 日志。
- 曾尝试给触摸屏改用 GPIO 中断（GPP_U pin18，gpio_base 210），因 pin 坐标解析/ACPICA 限制未打通，当前保持轮询。

## 10. 编译/加载自制 kext 的坑

- 独立编译的 kext 必须自带 `KMOD_EXPLICIT_DECL` 入口，否则缺 `kmod_info` 加载失败。
- 需 ad-hoc 签名（`codesign -s - --force --deep`），否则内核拒绝加载。
- 改完 config 必跑 `ocvalidate`（与 OpenCore 同版本）。
- WhateverXe DEBUG 构建在本机图形初始化阶段 1/4 进度条处黑屏（上游预编译与自编译均复现，与调试参数无关）；release 构建不输出 `-wexdbg` 日志。

## 11. Wi-Fi / 蓝牙

- ForbiddenItlwm 0.8.0 + `itlwm_he=1`：PHY 显示 `802.11a/n/ac/ax`，5GHz 可用（实测进入 HE 物理模式）；**6GHz/6E 仍无**（itlwm 限制 + macOS 6E 仅 Apple Silicon）。
- AirDrop 依赖 `-btleadv` 与 BTLEAdvFixup，且要求蓝牙固件版本匹配当前 macOS build；系统升级后若 AirDrop 失效，先升级这两个组件。
- 蓝牙偶发连不上：进一次 macOS 再重启通常恢复（固件状态残留）。

## 12. 绿条之外的显示问题

- 睡眠唤醒后内屏黑但系统仍在跑：属于 eDP 唤醒时序问题，S0ixStandby 方案已在 0.10.11 修复；若升级 WhateverXe 后复现，回退组合并核对版本配对。
- 外接显示：MST 扩展坞不受 WhateverXe 支持，见 [第 15 节](#15-外接显示mst-扩展坞不支持)。

## 13. 常用诊断命令

```bash
# 当前加载的第三方 kext
kmutil showloaded --list-only | grep -v com.apple

# 查看 NVRAM boot-args
nvram -p | grep boot-args

# 睡眠/唤醒历史与计数
pmset -g log | grep -E 'Sleep|Wake|DarkWake|due to LID0'
pmset -g log | grep -c "Entering Sleep"; pmset -g log | grep -c "DarkWake"; pmset -g log | grep -c "due to LID0"

# 电池 raw 容量（睡眠掉电判据）
ioreg -r -c AppleSmartBattery | grep -E "AppleRaw(Current|Max)Capacity"

# 内置麦状态
ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'

# 触控板/触摸屏 VoodooInput 实例数（正常应为 2）
ioreg -lw0 | grep -c '+-o VoodooInput '

# 电源与唤醒源
pmset -g assertions
```

## 14. 睡眠耗电异常（P0）

**现象**：合盖睡眠约 14.5%/h（约 5.5–6.5W），6 小时左右耗尽电池；睡眠期间机身发热明显。唤醒风暴（LID0 每 3–7 分钟伪唤醒）可通过 `pmset -a lidwake 0` 归零，但耗电不变。

**实测数据**：

| 轮次 / 条件 | 睡眠时长 | DarkWake / LID0 | raw 容量 | 速率 |
|---|---|---|---|---|
| 轮 2 基线（2026-12-22，无蓝牙改动） | 5888s（98.1min，单次） | +0 / +0 | 9090 → 6932 | **14.5%/h** |
| 轮 3 禁蓝牙三 kext（2026-12-22 22:31 → 23 07:05，整夜 8.56h） | 30807s（9 段，最长 4.45h） | +8（全为 RTC/Maintenance）/ +0 | 9090 → 1726 | **9.46%/h（−35%，约 −5%/h）** |

轮 3 明细：禁 `IntelBluetoothFirmware + BlueToolFixup + BTLEAdvFixup` 后无 LID0 伪唤醒；>2h 后出现 powerd `CSPNEvaluation`/`travelEngine` 定时器触发的 RTC Maintenance DarkWake（每次 0–5s，能耗 <1%，`tcpkeepalive=0`/`powernap=0` 关不掉）；`Charge:xx%` 日志严重滞后，跨段掉电只能用睡前/醒后 raw 端点。

**三层归因（更新）**：

1. **主因**：平台进不了深度 S0ix，合盖后实为关屏运行态。WEX 0.9.0-s0ix 的 S0ix 就绪属性（`WEXDisplay13DC9PwrOffReady / TGLCSBRecheckReady / TGLHostObservationRouted / WEXPanelTimingReady / XELPVideoIRQReady / WhateverXeForceWakeIRQProtected`）虽全 Yes，但属性就绪 ≠ 实际进入低功耗，阻塞点在 WEX 之外。
2. **首个显著阻塞项 = 蓝牙链**：禁蓝牙三 kext 降 35%。其中 BTLEAdvFixup 只挂 `IOResources`，实际 hook `/usr/sbin/bluetoothd` 与 `IOUSBHostFamily`（扩展广播 `BTLEAdvAdvSets`/`BTLEAdvExtAdv*` 与 IRK 身份解析），让 Intel AX211 持续广播以支持 Continuity/AirDrop/Handoff —— 代价是 USB 挂载的 BT 控制器无法进低功耗。可用 `-btleadvoff` 关闭广播但保留蓝牙链路（`-btlenoscan` 关扫描，`-btleadvlog` 发布 ioreg 统计）。
3. **放大器 1**：盖子霍尔传感器抖动 → LID0 3–7min/次伪唤醒（`lidwake=1` 时）；`lidwake=0` 可消除。
4. **放大器 2**：`standby=0` + `hibernatemode=0` 无深睡兜底。

**已排除**：AweSun 卸载、`-tgldmic` 恢复、WhateverXe 0.9.0-s0ix 三变量均非主因；触摸屏轮询在深睡中会停（`setPowerState(0)` → `stopInterrupt()`），非直接嫌疑；kext 的 IOLog 不进 unified log，判据只用 raw 容量差 + pmset 计数；本机 unified log 基本为空（轮 3 后 `log show` 0 行），取证靠 ioreg 属性 + pmset 计数 + raw 容量。

**测前统一基线**：

```bash
# 电池 ≥95%、拔全部外设、桌面静止
sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0
```

**待续单变量排查**：轮 3b 只关 BTLEAdvFixup 广播（`-btleadvoff`，保留蓝牙鼠标/耳机）→ 轮 4 禁 ForbiddenItlwm → 轮 5 触摸屏 TPL1 不枚举 → 轮 6 去 `-tgldmic` → 轮 7 禁 S0ixStandby 对照 → 轮 8 `standby=1 hibernatemode=25` 兜底。每轮只改一个变量、改前备份、U 盘兜底 EFI 不动。

相关脚本：`scripts/wex090-s0ix-status.sh`（S0ix 属性检查）、`scripts/restore-after-sleep-test.sh`（恢复日常 pmset/boot-args）。

## 15. 外接显示：MST 扩展坞不支持

**现象**：Dell DA310（DP 口在其他电脑实测正常）与 Dell Pro Dock WD25（多屏 MST 坞）接本机 3 个 USB-C 口（SS01/SS02/TB4）均无外接画面；USB 侧正常枚举（Fresco Logic Hub / Realtek LAN / Synaptics VMM8431 / K2 DOCK HID）；冷启动 BIOS 阶段外接屏也无画面；`system_profiler` 仅内屏，`AppleIntelFramebuffer@1/@2` 无 `IODisplayConnect`。期间试过 WhateverXe 0.9.0 原始补丁版仍不识别，已回滚。

**判断**：WhateverXe README 明确「MST and Thunderbolt-managed outputs are unsupported」；两台坞均为 MST 方案，失败更可能是坞不受支持，而非 WEX 版本问题。

**下一步**：用**直连 USB-C→HDMI/DP（SST，非 MST）适配器**或 USB-C 显示器做对照；若 SST 也不亮再查显示端口/驱动。

## 16. 触控板 VoodooInput 竞态（带 dock 冷启动）

**现象**：带扩展坞冷启动时偶发触控板全无反应；`ioreg -lw0 | grep -c '+-o VoodooInput '` 只有 1（正常为 2）。拔掉 dock 重启恢复（2 个实例：TPD0 触控板 + TPL1 触摸屏）。

**根因（推断）**：VoodooI2C 2.9.1 `NativeEngine::start()` 先 `registerService` 后 `setProperty("VoodooInputSupported")`，启动时序竞态导致 TPD0 引擎未生成 VoodooInput 子节点。

**规避**：带 dock 冷启动发现触控板失效时拔 dock 重启。

## 17. 快捷键映射（F6~F11 / 小爱键）

链路：`SSDT-TM2117-HOTKEY.aml`（重定义 WMID `QV20`，配合 config 的 `QV20→XV20` ACPI Patch，把 WMI 事件转成 PS2 扩展扫描码）→ VoodooPS2Keyboard `Custom ADB Map`（`e076=69`、`e070=4F`、`e072=40`、`e073=6A`、`e037=50`）→ keycode → 守护 `com.tm2117.hotkeys` 读取 `keymap.json` 执行命令。

| 按键 | keycode | 动作 | 来源 |
|---|---|---|---|
| 小爱键 | 104 | 打开 Siri | PS2 原生 |
| F6 | 105 | 显示器设置 | WMI event 1 → `e076=69` |
| F7 | 79 | 区域截图存桌面 | WMI event 2 → `e070=4F` |
| F8 | 64 | 任务视图 / Mission Control | WMI event 3 → `e072=40` |
| F9 | 106 | 系统设置 | WMI event 0x1B → `e073=6A` |
| F11 | 80 | 全屏截图存桌面 | 物理 PrintScreen 扩展码 `E0 37` → `e037=50` |

要点：

- F6 与 F11 是两条独立来源：F6 走 WMI event 1（注入 `e076=69`），F11 走物理 `E0 37`（VoodooPS2 原始映射表 `e0 37→0x69` 会与 F6 撞码，已改为 `e037=50`）。
- Fn+F7 为普通 F7（keycode 98），不绑定动作；Fn+Esc 切换 Fn 锁；F12（Insert）无任何键盘/WMI 事件，不可映射。
- 不要选 keycode 107/113：它们同时是 macOS 亮度−/亮度+，会误触发 BrightnessKeys。
- 安装：`scripts/install-hotkeys.sh`；仅改 `keymap.json` 时无需重新授权，`launchctl kickstart -k gui/$(id -u)/com.tm2117.hotkeys` 生效。
- 守护二进制必须 **ad-hoc 签名且 Identifier 固定**（脚本已处理），否则系统设置里「输入监控 / 辅助功能」开关显示开启但 TCC 实际校验失败；重新编译后 CDHash 变化，需在系统设置删除旧条目重新添加。
- 需要授予：输入监控 + 辅助功能 + 屏幕录制（截图）。

## 18. 重启后静音无效（VoodooHDA_BL 静音修复）

**现象**：扬声器静音后重启（或开机恢复音量时）静音被悄悄解除。

**根因**：`VoodooHDAEngine::volumeChanged()` 的 `mEnableVolumeChangeFix` 全 mixer 循环会改写共享 codec 的 DAC nid16 amp 并清掉 mute 位；输入引擎也会执行同一循环，用输入设备 mixer 值改写扬声器输出。

**修复**：源码补丁见 `patches/voodoohda-mute-fix/`（`VoodooHDAEngine.cpp.patch` + `VoodooHDAEngine.h.patch`）：

- 增加 `mMuted` 记录静音状态；静音时音量恢复/变化保持 `SOUND_MIXER_PCM=0`；
- 全 mixer 循环与 `mEnableMuteFix` 的 PCM 路径限定仅在输出引擎（`ossDev == SOUND_MIXER_VOLUME`）执行；
- 构造函数显式初始化缓存状态。

EFI 中的 `VoodooHDA_BL.kext` 已替换为修复版二进制（631,168 B，sha256 `2520fb9185ae2598e5d5ed6931d444ffd2e7cd0e3c8bda9a7f2710de60879e29`）。验证：静音 70% 时 440Hz 幅度 0.0018（静音），取消静音 0.51（有声）。
