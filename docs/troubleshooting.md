# 已知问题与排障

本机踩过的坑按现象归类。命令均在本机 macOS 上执行。

## 1. 冷启动首次登录界面竖向绿条

**现象**：冷启动进入登录界面（用户选择/输密码界面）时，屏幕水平正中出现一条贯穿全高的绿色竖条（约 214px 宽，内部 53.33px 周期横条），整屏偏蓝，底部有黄色横条；登录进桌面后立即消失；锁屏解锁不出现；安全模式不出现。

**根因**：登录界面默认壁纸 `/System/Library/Wallpapers/.default/DefaultAerial.heic` 是 **HEVC 4:4:4**（`hvcC chroma_format=3`）。本机（Iris Xe `8086:46A6` + WhateverXe）在 CoreImage + Metal(GPU) 路径渲染 4:4:4 双平面 YUV 时色度采样错误；软件渲染、ImageIO 解码、4:2:0 / BGRA / JPEG / PNG 均正常。

**修复（已实测）**：把登录默认壁纸替换为同画面的 4:2:0 HEIC 只读镜像（APFS 卷 `LoginWP` + `/etc/fstab` `noauto` + LaunchDaemon 开机挂载到 `/System/Library/Wallpapers/.default`）。仓库 `scripts/` 提供 `install-loginwp.sh` / `fix-loginwp.sh` / `uninstall-loginwp.sh`。

用 `scripts/make-loginwp-assets.sh` 本机生成 4:2:0 素材（约 786 KB），不必手工跑 `sips`：`bash scripts/make-loginwp-assets.sh` 默认输出到 `./loginwp-assets/`，把其中的 `DefaultAerial.heic` / `DefaultAerial.jpg` 拷进 `LoginWP` 卷再跑 `install-loginwp.sh` 即可。只在系统壁纸画面或文件名变化时才需要重新生成。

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

> 注意：睡眠**功能**正常不代表省电。真 S0ix 进不去（SLP_S0 恒 0、封装 C2–C10 全 0%、GT 常驻 C0），2026-12-26 已定案改用 S4 兜底：AC 与电池统一 `hibernatemode 25, standby 1`，四条睡眠路径均走 S4，95 min 长时实测 −0.26%（约 0.16%/h），唤醒按电源键。见 [第 14 节](#14-睡眠耗电异常p0) 与 [睡眠专题](sleep.md)。另：12-26 熄屏场景（T0b）出现 `IGAccelDisplayPipe` 停摆 → WindowServer 看门狗挂死，与上游 #252 同平台同症状类别、机制高度同构（未证实同一 bug），合盖 S4 路径不复现。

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

## 5. 电池读数异常（循环 65535 / 设计容量与满充颠倒）

本机为第三方电池，但 65535 与容量颠倒**不是**电池本身的数据问题，而是两个可定位的读取逻辑缺陷：

- DSDT `BAT0._BIX` 索引 8（CycleCount）保留未知值 `0xFFFFFFFF`，VirtualSMC `B0CT::readAccess` 截断低 16 位后得到 65535；
- `_BIX` 返回的设计容量小于满充容量时，SMCBatteryManager `validateData` 会强制交换两值，导致设计与满充颠倒。

处理方式见 [patched-kexts.md](patched-kexts.md) 的 SMCBatteryManager 行（三处等长二进制补丁；仓库 EFI 内为未打补丁的原版二进制）。补丁后应为 `CycleCount=0` / `DesignCapacity=9090` / `Full Charge Capacity=9328` / Condition Normal。充放电与电量百分比显示本身正常。

掉电判据一律用 `AppleRawCurrentCapacity` 差值，不信 `Charge:xx%` 陈旧读数。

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

**现象**：合盖睡眠历史基线 14–17%/h（电池 71.83 Wh，对应约 **10–12 W**；旧文档「5.5–6.5 W」是换算错误），6 小时左右耗尽电池；睡眠期间机身发热明显。唤醒风暴（LID0 每 3–7 分钟伪唤醒）可通过 `pmset -a lidwake 0` 归零，但耗电不变。

> 完整实测表（轮 1–9b + T0–T4）、测量口径校准、S0ix 诊断路径与最终结论见 [睡眠专题](sleep.md)。

**2026-12-26 定案**：T0–T4 完成。CPU 侧睡眠健康（P 核 C6 99.9%、E 核 C7 86.5%），但封装 C2–C10 全 0%、GT 常驻 C0、`DC_STATE_EN 0x0`（DC5/DC6 未进）、SLP_S0 恒 0；`cstates=0x1ff` 与 `s0ixfn=0x198` 两个单变量均无效。**已落地兜底**：AC 与电池统一 `sudo pmset -a hibernatemode 25 standby 1`，合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠**四条路径均走 S4**；唤醒统一按一下电源键 → 锁屏输密码 → 十几秒恢复（开盖不亮）。12-23 干净基线 9.4 min −4 raw 为**该段总掉电 0.04%**（折合约 0.27%/h）；10:05–11:41 长时合盖 **95 min 19 s** 无任何 Wake/DarkWake/Deep Idle，9328 → 9304 mAh（**−24 mAh / −0.26%**，含开机后约 2 min 负载与满充附近 gauge 漂移），折合约 **0.16%/h、约 0.12 W**，`kern.boottime` 更新、`sleepimage` 重建、`ShutdownCause 5` 完整、无新崩溃。真 S0ix 无现成解（缺 PEP `INT33A1`）。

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
5. **假设（已间接排除）**：`-disablegfxfirmware` 关掉 GuC 后 host-RPS 拿不到活动采样，GT 疑为常驻 RP0（上游 [WhateverXe #176](https://github.com/b00t0x/WhateverXe/issues/176)；该帖中「TM2117 / 46A6 / 14.5%/h」数据点为本仓库作者本人提交，与 `docs/sleep.md` 轮 2 同源，不属第三方独立复现）。T0/T1 实测显示 GT 全程 C0，但封装 C 状态与显示电源门控同样为 0，主因在显示/封装电源域而非单纯 host-RPS 频率；上游 RC6 governor 的整机功率收益在噪声内（约 0.1 W）。GPU 利用率上报已由现役 `6d4e31d5` 二进制版 WhateverXe 补齐（见[第 19 节](#19-gpu-利用率读不到--恒-0)）。

**已排除**：AweSun 卸载、`-tgldmic` 恢复、WhateverXe 0.9.0-s0ix 三变量均非主因；触摸屏轮询在深睡中会停（`setPowerState(0)` → `stopInterrupt()`），非直接嫌疑；kext 的 IOLog 不进 unified log，判据只用 raw 容量差 + pmset 计数；本机 unified log 基本为空（轮 3 后 `log show` 0 行），取证靠 ioreg 属性 + pmset 计数 + raw 容量。2026-12-26 追加排除：`cstates=0x1ff`（T4a）、`s0ixfn=0x198`（T4b）、`-s0ixd3/-s0ixl12/-s0ixclkpm + s0ixd3skip=463e`（轮 9/9b）、S0ixSleep 0.1.8（轮 15）、`GFX0 _PR0/_PR3`（固件本就没有，iGPU 全程 D0）、GT 频率（见上第 5 条）。

**测前统一基线**：

```bash
# 电池 ≥95%、拔全部外设、桌面静止
sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0
```

**单变量排查已完成**：轮 3b（`-btleadvoff`，导致蓝牙控制器持久失效，**切勿使用**）→ 轮 4 禁 ForbiddenItlwm（无改善）→ 轮 5 触摸屏 TPL1 不枚举（−3.1%/h）→ 轮 6 去 `-tgldmic`（无改善）→ 轮 7 禁 S0ixStandby（持平）→ 轮 8A/9/9b（S0ix 解锁组合，无改善）→ T4a/T4b（原生 C 状态上限、PEP DPOF，均无效）→ **S4 兜底已落地**。剩余仅 WhateverXe #299 显示电源井补丁一条低确定性路径（无 `46A6` 实测，且本机叠加 NVMe 链路限制），不建议冒险。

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

## 19. GPU 利用率读不到 / 恒 0

> 与 #176 的关系：现役 `6d4e31d5` 已补齐利用率上报，但 #176 中「关 GuC 后 GT 钉 RP0」仍是**未证实假设**。2026-12-26 T0/T1 实测：GT 确实全程 C0，同时封装 C2–C10 全 0%、`DC_STATE_EN 0x0`、SLP_S0 恒 0，说明主因在显示/封装电源门控，而非单纯的 host-RPS 频率；上游 RC6 governor 的整机收益在噪声内（约 0.1 W）。

**现象**：Stats 的 GPU 面板利用率恒为 0，或 `ioreg` 里根本查不到 `Device Utilization %` 键；其余核显功能（Metal 2、1536 MB 动态显存、亮度、内屏）正常。

**根因（两条叠加）**：

1. **GuC 被关闭**：`-disablegfxfirmware` 是 WhateverXe 加速的必需参数（去掉后加速完全失效，已实测证伪并回滚），而利用率上报正是经由 GuC / host-RPS 采样链路获取，所以该链路先天不完整。
2. **WEX 版本差异**：是否向上报 `Device Utilization %` 取决于 EFI 内 WhateverXe 二进制的版本。本项目的自编译合并版 `2f12a73b`（2,140,344 B，0.9.0 + S0ix + 三星 OLED）**不含**利用率上报；现役 `6d4e31d5`（2,141,008 B，sha256 `6d4e31d507dfb768b51530ec6de11b02ae6e0678f1effaed1a5340d0a7c9e7bf`）在其基础上带 `TGLUtilizationSample` / `TGLUtilizationStatsReady` / `Device Utilization %`，S0ix 与 OLED 相关属性全部保留。**上游无该二进制对应的源码**，只能整二进制替换。

**取值与确认命令**：

```bash
# 1) 精确取值（有值即上报正常）
ioreg -lw0 -r -c IntelAccelerator | grep -oE '"Device Utilization %"=[^,}]*|"gartUsedBytes"=[^,}]*'

# 2) 看该属性是否真的被发布（找不到 PerformanceStatistics 里的键即为旧二进制）
ioreg -lw0 -r -c IntelAccelerator | grep -i 'PerformanceStatistics' -A 30 | grep -i 'Utilization\|gart'

# 3) 核对当前实际加载的 WhateverXe 版本
kmutil showloaded --list-only | grep -i WhateverXe
```

**解决方式**：把内置 ESP 里的 `WhateverXe.kext/Contents/MacOS/WhateverXe` 换成 `6d4e31d5` 版本，`config.plist` 不动，重启加载。

```bash
diskutil mount disk0s1                                   # → /Volumes/EFI
sudo cp -R /Volumes/EFI/EFI/OC/Kexts/WhateverXe.kext ~/whateverxe-backup.kext   # 备份旧版
sudo cp ~/Downloads/WhateverXe-6d4e31d5 /Volumes/EFI/EFI/OC/Kexts/WhateverXe.kext/Contents/MacOS/WhateverXe
shasum -a 256 /Volumes/EFI/EFI/OC/Kexts/WhateverXe.kext/Contents/MacOS/WhateverXe  # 应为 6d4e31d5…
xattr -d com.apple.quarantine /Volumes/EFI/EFI/OC/Kexts/WhateverXe.kext 2>/dev/null
diskutil unmount /Volumes/EFI
sudo reboot
```

- 只替换这一个二进制，boot-args 与 `config.plist` 完全不变；`-disablegfxfirmware` 继续保持。
- 若替换后仍恒 0，先确认启动源是内置 ESP 而不是 U 盘（U 盘里那份通常是旧 `2f12a73b`），再用上面的 `kmutil showloaded` 核对实际加载版本。

**配套 Stats 内存字段补丁**：Stats 3.1.4 读 `PerformanceStatistics["In use system memory"]`，而 `IntelAccelerator` 实际发布的是 `gartUsedBytes`，因此「内存占用 / 内存使用历史」无值。**只替换字符串本身是无效的**：该键名是 Swift 编译期字符串字面量，长度硬编码在机器码里（x86_64 为 `movabsq $0xD000000000000014,%rdi`，fat offset `91056`；arm64 为 `mov x0,#0x14` + `movk x0,#0xd000,lsl#48`），仅把字符串换成短键名 + NUL 填充，Swift 仍按 20 字节构造出 `gartUsedBytes\0\0\0\0\0\0\0`，查字典返回 nil → n/a。正确做法：**同时把 x86_64 与 arm64 两个切片的长度常量 `0x14`(20) 改为 `0x0d`(13)**，覆盖双切片；再 ad-hoc 重签 framework 与外层 app（`SMC.Helper` 保持官方签名）；最后 `defaults write eu.exelban.Stats update-interval -string Never` 关闭内置更新器（ad-hoc 签名无 Team ID，DMG 校验必失败）。脚本见 `scripts/patch-stats-gpu-memory.sh`，实测 `gartUsedBytes` 可读（约 518 MB）、面板出数。**Stats 升级会覆盖补丁，升级后需重跑脚本并再次关闭自动更新**。仓库不随附打过补丁的 framework，见 [patched-kexts.md](patched-kexts.md)。

**补不出来的部分**：ANE 利用率、FPS 无值属 Stats v3.1.4 的编译期裁剪（`#if arch(arm64)`）与平台数据源缺失（ANE 需 Apple Neural Engine + IOReport Energy Model，FPS 需 DCP swap 通道），Intel 平台无法通过 EFI 或二进制补丁补出。
