# 睡眠与睡眠耗电（TM2117）

本机睡眠功能是**通的**，但 macOS 侧进不了真 S0ix，所以合盖耗电曾长期停在 14–17%/h。**2026-12-26 已定案**：AC 与电池统一 `sudo pmset -a hibernatemode 25 standby 1`，合盖、 菜单睡眠、电源键短按、空闲自动睡眠四条路径均走 S4，长时实测 95 min **−0.26%**（约 0.16%/h）；真 S0ix 常规路线已走完，无现成解。排障索引见 [troubleshooting.md](troubleshooting.md)，原始采样索引见 [sleep-tests-20261226.md](sleep-tests-20261226.md)。

## 1. 结论（2026-12-26）

| 问题 | 结论 |
|---|---|
| 耗电有没有解 | **有解，已落地**：AC 与电池统一 `hibernatemode 25, standby 1`，四条睡眠路径均走 S4，95 min 长时实测 −0.26%（约 0.16%/h），无黑屏挂死 |
| 开盖即亮 + 约 0.4 W 的真 S0ix | **无现成解**：T0–T4 与 2026-12 全网社区方案均排除（详见第 4 节） |
| Windows 走哪种 | 原生 Modern Standby（S0ix / DRIPS），不是 S3/S4，`powercfg /a` 中无 S3 |
| 根因 | CPU 核心睡眠正常，但 **GT 全程停 C0、显示 DC5/DC6 从未进入、封装 C2–C10 全 0%、SLP_S0 恒 0**；macOS 缺 Intel PEP 跨电源域协调，`S0ixStandby 0.10.11` 只能在 S0 上模拟睡眠 |

**S4 兜底的方式与代价**：AC 与电池同一套策略，四条睡眠路径（合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠）都走 S4；唤醒统一按一下电源键 → 锁屏输密码 → 十几秒恢复，**开盖不亮**。日常按此使用即可，插电也不再走 S0 睡眠。

## 2. 睡眠能力现状

| 项目 | 状态 | 依赖 |
|---|---|---|
| 合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠 | ✅ 四条路径均走 S4（开盖不亮，按电源键唤醒） | `powerd`（`hibernatemode 25, standby 1`）；`SSDT-LIDWAKE` 仅用于 S0 路径的盖子事件 |
| S4 唤醒 | ✅ | 按一下电源键 → 锁屏输密码 → 十几秒恢复（开盖不亮） |
| 电源键唤醒 | ✅ | `-s0ixpwrbtnwake` |
| 键盘 / 触控板唤醒 | ✅ | `DeepIdleInputWake` + VoodooPS2 / VoodooI2C |
| 外接键鼠 / USB 唤醒 | ✅ | `USBToolBox` + `UTBMap` |
| 深睡（Deep Idle）进出 | ✅ | `S0ixStandby` + `SSDT-DEEPIDLE` + `SSDT-PEPFWD` |
| 睡眠耗电 | ✅ 已兜底（S4） | 见第 1 节 |

相关 boot-args：`-wex-d13-dc9-pwroff -wex-s0-csb-resync -s0ixwifipm -s0ixpwrbtnwake -s0ixecwake`。

**功能正常 ≠ 省电**：这些参数与补丁让机器能睡、能醒、能深睡进出，但 SLP_S0 驻留始终是 0%，合盖期间 SoC 没有真正降耗。

**已知稳定性问题（T0b，2026-12-26）**：熄屏约 16 秒后 `IGAccelDisplayPipe` 停止调度，WindowServer 阻塞在 `CoreDisplay → IOKit → IOGraphicsFamily`，约 7 分钟后触发 `userspace_watchdog_timeout.spin`（用户态看门狗，不是内核 panic）。合盖 S4 路径不经过该显示门控状态，未复现。规避：电池下把 `displaysleep` 设为 0，或确保「只熄屏、系统仍醒着」不要出现；也可直接走 S4。上游 [WhateverXe #252](https://github.com/b00t0x/WhateverXe/issues/252) 是同平台的显示唤醒 gate 竞态修复，见第 6 节。

## 3. 耗电实测汇总

历史轮次（同一台机、电池供电、关外设、`sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0`，速率由唤醒后 raw 容量差换算）：

| 轮 | 变量 | 起测电量 | 时长 | 速率 | 相对基线 | 结论 |
|---|---|---|---|---|---|---|
| 1（历史） | `lidwake=0`、无外设 | 满 | 1h 级 | 14–17%/h | — | 基线，深睡未进 |
| 2 | 新环境基线（WEX 0.9.0-s0ix 合并版 + `-tgldmic`） | 满 | 98.1 min | **14.5%/h** | 基准 | 三处环境变化均非主因 |
| 3 | 蓝牙三 kext 禁用（整夜） | 满 | 8.56 h | **9.46%/h** | −5.0（−35%） | 蓝牙链是显著阻塞项 |
| 3b | 只关 BLE 广播 | — | — | 未测成 | — | `-btleadvoff` 会让蓝牙控制器持久失效，**切勿使用** |
| 4 | 禁 ForbiddenItlwm | 72.4% | 58.2 min | 15.6%/h | 无改善 | Wi-Fi 栈不是主因 |
| 5 | 触摸屏 TPL1 对 Darwin 不枚举 | 59% | 53.9 min | **11.4%/h** | −3.1（−21%） | 触摸屏链路显著耗电（低电量起测，可能略高估） |
| 6 | 去掉 `-tgldmic`（音频 DSP 不加载） | 59% | 55.7 min | 15.6%/h | 无改善 | SST DSP 不是主因 |
| 7 | 禁用 S0ixStandby | 84.7% | 108.7 min | 14.9%/h | 持平 | 非负贡献，保留 |
| 8A | `-s0ixtpmidle -s0ixlpssd3 -s0ixishpm -s0ixhdapm s0ixhdapg=0` | 66.2% | 1h 级 | 13.96%/h | 持平 | blocker 4→1（仅 CNVI），SLP_S0 仍 0% |
| 9 / 9b | `-s0ixd3 -s0ixl12 -s0ixclkpm` + `s0ixd3skip=463e` | — | — | 无改善 | — | 8B 路线已排除 |

> 功率口径：本机电池 9328 mAh × 7.7 V ≈ **71.83 Wh**，14–17%/h 对应约 **10–12 W**（旧文档「5.5–6.5 W」是按 14.5% × 约 40 Wh 误算的，已更正）。

2026-12-26 T0–T4（清醒态与单变量对照，电池供电）：

| 场景 | 测量 | 结果 |
|---|---|---|
| T0 亮屏空闲 10 min | RAPL 封装 5.98 W（末段 6.61 W）/ SMBus 4.98 W | PP0 3.27 W、PP1 核显 1.85 W |
| T1 熄屏空闲 | RAPL 4.31 W（末段 2.80 W）/ SMBus 3.81 W（末段 1.88 W） | PP1 核显降至 0.65 W |
| C 状态 | P 核 C6 98.3%→99.9%；E 核 C7 25.3%→86.5% | 封装 C2–C10 **全程 0%**，`MSR_IA32_PKG_GT_C0_ANY` ≈100% |
| 显示电源 | `DC_STATE_EN 0x0`（DC5/DC6 off） | 显示从未进低功耗态 |
| T3 S4 验证 | `hibernatemode 25` 合盖 15.5 min | 断电休眠、`sleepimage` 重建、唤醒需密码（坐实 S4）；12-23 干净基线 9.4 min −4 raw 的 **0.04% 为该段总掉电**，折合约 0.27%/h（约 0.2 W）；长时 95 min 实测见第 7 节 |
| T4a `cstates=0x1ff` | 单变量 | 封装 C 状态仍全 0%，SLP_S0 0 us → XNU C 状态上限不是卡点 |
| T4b `s0ixfn=0x198` | 单变量 | 仍无 DC5/DC6、GPU retained；跳过 PEP `_DSM` fn5/6 无效 |
| Windows 对照 | SleepStudy | 连 Wi-Fi 0.758 W / 1.05%/h（DRIPS 90.5%）；飞行 0.415 W / 0.578%/h（95.5%） |

## 4. 归因与已排除项

- **主因**：平台无法进入深度 S0ix。CPU 侧睡眠是健康的（P 核 C6 99.9%、E 核 C7 86.5%），但**封装级 C2–C10 全 0%、GT 常驻 C0、DC5/DC6 未进入、SLP_S0 恒 0**；ACPI 缺 PEP 设备 `INT33A1`，macOS 侧没有建立跨电源域协调的入口，`S0ixStandby` 只能在 S0 上模拟睡眠。
- **显著项（已实测）**：蓝牙链（−5.0%/h）、触摸屏链路（−3.1%/h）。叠加后剩余约 6.4%/h 仍指向封装/显示门控，而不是某个单一外设。
- **已排除**：Wi-Fi/itlwm、音频 SST DSP、S0ixStandby 本体、`GFX0 _PR0/_PR3`（固件本来就没有）、`cstates=0x1ff`、`s0ixfn=0x198`、`-s0ixd3/-s0ixl12/-s0ixclkpm`、S0ixSleep 0.1.8、PEP DPOF 握手、GT 频率（见下）。
- **GT 钉 RP0**：上游 [#176](https://github.com/b00t0x/WhateverXe/issues/176) 中「TM2117 / 46A6 / 14.5%/h」这条是本仓库作者本人提交的一手数据（与第 3 节轮 2 同源），不属于第三方独立复现；T0/T1 实测显示 GT 确实全程 C0，但封装 C 状态与显示门控同样为 0，说明主因在显示/封装电源域，单纯改 host-RPS 频率收益有限（上游 RC6 governor 的整机收益在噪声内，约 0.1 W），该项**已间接排除**。
- **对照**：同机 Windows Modern Standby 1.05%/h（飞行 0.578%/h）、DRIPS 90.5–95.5%，硬件与固件具备低功耗能力，差距在 macOS 电源管理侧。

## 5. 测量口径与命令

必须先校准口径，否则数字会差 4 倍：

1. **RAPL 能量单位**：本机 `MSR_IA32_*_ENERGY_STATUS` 是 **1/2^16 J（15.259 µJ/计数）**，不是常见的 1/2^14；按旧单位会虚报约 4 倍（24 W vs 6.6 W）。
2. **SMBus 电流**：`AppleSmartBattery` 的 `Amperage` 单位是 **1/8 mA**，拔电瞬间可能出现 64 位无符号回绕值，需按有符号转换。
3. **电池满充附近 `AppleRawCurrentCapacity` 会漂移**，唤醒后高负载也会污染容量差；短时窗口以 RAPL + SMBus 为主、raw 容量为辅。
4. **Deep Idle Halt 下 RAPL 封装能量不覆盖整机**：T4b 跨睡眠窗口按 RAPL 算 1.99/2.09 W，但同期电池 raw 差对应 10.8–12.4 W 且机身发热——**判功耗以长时电池容量差与发热为准**。
5. 免 root 读数可用 `iorep`（读 `pmtelemetry` 的 IOReport 通道，含封装/PP0/PP1 功率、每核 C 状态驻留）。

```bash
# 电量（睡前 / 醒后各一次，取差值；不要用 Charge:xx%）
ioreg -r -c AppleSmartBattery | grep -E "AppleRaw(Current|Max)Capacity|Amperage"

# 事件计数（睡前 / 醒后各一次，取差值）
pmset -g log | grep -c "Entering Sleep"
pmset -g log | grep -c "Wake from"
pmset -g log | grep -c "DarkWake"
pmset -g log | grep -c "due to LID0"

# 测前基线设置 / 测后恢复
sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0
sudo pmset -a lidwake 1 womp 1 ttyskeepawake 1

# 复核设置、断言与 S4 状态
pmset -g
pmset -g assertions
pmset -g custom | grep -E "hibernatemode|standby"

# S0ix 驻留 / blocker 与显示电源态
ioreg -lw0 | grep -iE "SLP_S0|S0ix|residency"
ioreg -lw0 -p IODeviceTree | grep -i "pc10"
ioreg -lw0 -r -c IOPCIDevice | grep -iE "46a6|pm="
```

**改 boot-args 的限制**：本机 SIP `csr-active-config=0x803`（NVRAM Protections enabled），`sudo nvram boot-args=...` 会报 `(iokit/common) not permitted`；且 OpenCore 每次启动都用 ESP 的 `EFI/OC/config.plist` 覆盖 boot-args。**要改参数只能改该配置文件**（实验脚本已实现自动备份/校验/恢复）。

## 6. 上游同平台对照：WhateverXe #252

[#252](https://github.com/b00t0x/WhateverXe/issues/252)（ADL-P `46A6`）描述 Display13 在 Deep Idle / S0ix **唤醒**瞬间与 `hwRestoreState`、中断重开、背光、HPD 争抢 `IOWorkLoop` gate：驱动持 `c.lock` 时对 `c.workLoop` 做一次性零重试 `tryCloseGate()`，失败即 `return false`，`fPagingState` 的 bit `0x20` 清不掉 → WindowServer 卡在 `sleepGate` 直至 120 s 用户态看门狗 panic。补丁（0.8.6 `c539a08` / 0.8.7 `7b9692c`）加了有界重试、BAR0/PG0 等待与「先放 `c.lock` 再拿 `c.workLoop`」的加锁顺序，实测 X1 Yoga Gen 7（同 `46A6`）28/28 次无挂死。

与本机 T0b 的关系：T0b 是**熄屏后**显示管线停摆、WindowServer 阻塞在 `CoreDisplay → IOKit → IOGraphicsFamily`；#252 是**唤醒时**抢 gate 失败触发 watchdog panic。两者同平台、同症状类别（显示电源状态切换处阻塞 + 用户态看门狗），**机制高度同构，但未证实是同一个 bug**。

可用性：本机 0.9.0-s0ix 源码 `restoreDisplay13ResourcesLocked()` 仍是持锁单次 `adlnWorkLoopTryClose()`、失败即 `return false`，`prepareDisplay13Wake()` 仍是单次读；但 0.9.0-s0ix 没有 `kern_display13_wake_gate.hpp` / `WEXDisplay13WakeGate` / `-wex-d13-sleep-wells`，**现役驱动没有这个修复**，需按 0.9.0 源码手工移植并重编译。边界：**它只修唤醒挂死，不修 S0ix 进不去、不降耗电**（SLP_S0 仍为 0）。本机已切 S4 兜底、不走 Deep Idle，移植优先级低。

## 7. 长时合盖实测证据链（95 min，2026-12-26）

| 项 | 记录 |
|---|---|
| 窗口 | 10:05–11:41，合盖 **95 min 19 s** |
| 睡眠事件 | 无任何 Wake / DarkWake / Deep Idle（四条唤醒源均未触发） |
| 容量 | 9328 → 9304 mAh，**−24 mAh / −0.26%** |
| 折算 | **约 0.16%/h、约 0.12 W** |
| 状态完整性 | `kern.boottime` 更新、`/var/vm/sleepimage` 重建、`ShutdownCause 5`、无新崩溃 |

口径说明：−24 mAh 含开机后约 2 分钟负载与满充附近 gauge 漂移，因此 0.16%/h 属上限估计；S4 生效的判据是「断电休眠 + `sleepimage` 重建 + 唤醒需密码」，不能只看掉电数字。原始逐秒采样与 `iorep` 通道数据见 [sleep-tests-20261226.md](sleep-tests-20261226.md)。

## 8. 剩余路径

- 第 10 项 GT 频率对照：已间接排除（见第 4 节）。
- 8B `-s0ixd3`：12-23 轮 9/9b 实测无改善。
- 第 9 项 S4 兜底：已完成并验证。
- 唯一剩余是自编译 WhateverXe [#299](https://github.com/b00t0x/WhateverXe/issues/299) 显示电源井补丁（RPL-P/RPL-U 有 PC10 99% 案例，但无 `46A6` 实测，且本机另叠 NVMe 链路限制），**确定性低、不建议冒险**。

## 9. 经验教训

- `-btleadvoff` 会造成蓝牙控制器持久无法开启（`Address NULL`、`IntelBluetoothFirmware` probe 失败），热重启/删 NVRAM/冷启动均未立即恢复，**不可作为日常参数**。
- 测耗电必须在 GPU 正常加速态下进行，否则数据不可比。
- 低电量段（<60%）掉电偏快，跨轮比较要看起测电量。
- 关掉某个 kext 前先确认它是否承担唤醒源（如 `S0ixStandby`、`DeepIdleInputWake`），否则会得到「省电但醒不来」的假象。
- 不要恢复 T4 实验参数（`cstates=0x1ff`、`s0ixfn=0x198`）；S4（`hibernatemode 25`）已是最终方案，不必再尝试其他深度改造。
