# 睡眠与睡眠耗电（TM2117）

本机睡眠功能是**通的**，但合盖耗电仍高（P0）。本文把「睡眠能力」「耗电实测」「归因结论」「待验证假设」和「测量方法」收在一起；排障索引见 [troubleshooting.md](troubleshooting.md)。

> 一句话结论：四种唤醒源全通，但平台进不了深度 S0ix——合盖后实为「黑屏运行态」，基线 **14.5%/h**（约 8–10 W，机身可感知发热）。显著阻塞项是**蓝牙链**（−5.0%/h）与**触摸屏链路**（−3.1%/h）；Wi-Fi、音频 DSP、S0ixStandby 均已排除。

## 1. 睡眠能力现状

| 项目 | 状态 | 依赖 |
|---|---|---|
| 合盖睡眠 / 开盖唤醒 | ✅ | `SSDT-LIDWAKE`（EC GPE `0x6e`）+ `lidwake` 开启 |
| 电源键唤醒 | ✅ | `-s0ixpwrbtnwake` |
| 键盘 / 触控板唤醒 | ✅ | `DeepIdleInputWake` + VoodooPS2 / VoodooI2C |
| 外接键鼠 / USB 唤醒 | ✅ | `USBToolBox` + `UTBMap`，允许 USB 唤醒 |
| 深睡（Deep Idle）进出 | ✅ | `S0ixStandby` + `SSDT-DEEPIDLE` + `SSDT-PEPFWD` |
| 睡眠耗电 | ⚠️ P0 未解决 | 见下文实测 |

相关 boot-args：`-wex-d13-dc9-pwroff -wex-s0-csb-resync -s0ixwifipm -s0ixpwrbtnwake -s0ixecwake`。

**功能正常 ≠ 省电**：这些参数/补丁让机器能睡、能醒、能深睡进出，但 S0ix 驻留仍是 0%，合盖期间 SoC 没有真正降到低功耗态。

## 2. 耗电实测（同一台机、同一测量协议）

全部为电池供电、关外设、`sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0` 后的合盖测试；速率一律由唤醒后 `AppleRawCurrentCapacity` 差值换算。

| 轮 | 变量 | 起测电量 | 时长 | 速率 | 相对基线 | 结论 |
|---|---|---|---|---|---|---|
| 1（历史） | `lidwake=0`、无外设 | 满 | 1h 级 | 14–17%/h | — | 基线，深睡未进 |
| 2 | 新环境基线（WEX 0.9.0-s0ix 合并版 + `-tgldmic`） | 满 | 98.1 min | **14.5%/h** | 基准 | 三处环境变化均非主因；归因基准 |
| 3 | 蓝牙三 kext 禁用（整夜） | 满 | 8.56 h | **9.46%/h** | −5.0（−35%） | 蓝牙链是显著阻塞项；维护唤醒能耗 <1% |
| 3b | 只关 BLE 广播（`-btleadvoff` / 只禁 BTLEAdvFixup） | — | — | 未测成 | — | `-btleadvoff` 会让蓝牙控制器无法开启且持久，切勿使用 |
| 4 | 禁 ForbiddenItlwm | 72.4% | 58.2 min | 15.6%/h | 无改善 | Wi-Fi 栈不是主因 |
| 5 | 触摸屏 TPL1 对 Darwin 不枚举（蓝牙正常） | 59% | 53.9 min | **11.4%/h** | −3.1（−21%） | 触摸屏链路显著耗电（该轮低电量起测，速率可能略高估） |
| 6 | 去掉 `-tgldmic`（音频 DSP 不加载） | 59% | 55.7 min | 15.6%/h | 无改善 | SST DSP 不是主因，内置麦不必牺牲 |
| 7 | 禁用 S0ixStandby | 84.7% | 108.7 min | 14.9%/h | 持平 | S0ixStandby 非负贡献，保留 |
| 8A | S0ix 解锁组合（`-s0ixtpmidle -s0ixlpssd3 -s0ixishpm -s0ixhdapm s0ixhdapg=0`） | 66.2% | 1h 级 | 13.96%/h | 持平 | blocker 4→1（仅剩 CNVI），但 `SLP_S0` 仍 0%、PC10=0，未进 S0ix |

按轮 3 + 轮 5 叠加估算：蓝牙 −5.0、触摸屏 −3.1，合计约 −8.1%/h，剩余约 6.4%/h 仍待归因（OLED 面板 / NVMe / EC / 其他 PCI 设备）。

## 3. 归因结论

- **主因**：平台无法进入深度 S0ix。证据取自 `ioreg` 与 S0ix 诊断路径——`Last sleep type` / residency 显示未驻留，`SLP_S0` 计数为 0%，PC10 恒 0（C-state 未下探），8A 之后唯一剩余 blocker 是 CNVI（Wi-Fi 侧）。12-25 复核进一步指向固件侧：本机 ACPI 中缺少 PEP 设备 `INT33A1`，macOS 侧缺少建立 S0ix 驻留路径所需的入口，这与「blocker 收敛到 1 个后 `SLP_S0` 仍为 0%」的观察一致。
- **显著项（已实测）**：蓝牙链（Intel BT USB 活动 + BLE 广播）、触摸屏链路（GXTP7936 + I2C1 LPSS，轮 5 不枚举后 11.4%/h）。
- **已排除**：Wi-Fi/itlwm（轮 4）、音频 SST DSP（轮 6）、S0ixStandby（轮 7）、WEX 的 S0ix 属性——属性全 Yes 但不省电，说明「属性就绪 ≠ 实际进入低功耗」。
- **放大器**：`standby=0` + `hibernatemode=0`（没有深睡兜底）；LID0 霍尔抖动（已用 `SSDT-LIDWAKE` + 事件计数验证压制）；维护唤醒（RTC DarkWake，能耗占比 <1%，不是主体）。
- **对照**：同一台机器在 Windows 下 Modern Standby 为 **1.05%/h**、HW DRIPS 90.5%。硬件具备低功耗能力，差距在 macOS 侧电源管理链路。

## 4. 待验证与下一步

按优先级排列，每轮只改一个变量：

1. **8B：`-s0ixd3`**（配合 8A 的解锁组合）——目标是把唯一 blocker（CNVI）也放掉，观察 `SLP_S0` 是否开始计数。
2. **9：兜底形态**——`standby=1 hibernatemode=25`，用休眠换续航（会牺牲唤醒速度与部分外设状态），作为「短期可用方案」评估。
3. **10：GT 频率对照**——`-disablegfxfirmware` 关掉 GuC 后 host-RPS 无活动采样，GT 疑常驻 RP0（上游 [WhateverXe #176](https://github.com/b00t0x/WhateverXe/issues/176) 已有 ADL-U `46A8`、RPL-HX 复现）。它只影响合盖前的活跃/半活跃态功耗，**不能解释睡眠中的掉电**，所以排在 S0ix 之后；若上游 RC6 计数器 governor 落地，再自编译一版做单变量对照。
4. **GFX0 电源资源**：全量反编译 DSDT + 19 个原厂 SSDT 后确认 `\_SB.PC00.GFX0` 只有 `_ADR`，原厂未提供 `_PR0/_PR3`，也没有 GPU 电源资源——因此 macOS 无法通过标准 ACPI 把 iGPU 下到 D3hot，与观测到的 `00:02.0 46a6 pm=D0` 全程恒定一致。`SSDT-GFX0-PR` 草案仅在项目内留档，未部署。

## 5. 测量协议与命令

**协议**：电池供电、断外设、`lidwake 0`、单变量、测前备份 config、U 盘兜底 EFI 不动；掉电判定只用 raw 容量差值，**不要用 `Charge:xx%`**（该读数滞后，整夜测试中曾出现 100% 停留一小时再跳变的情况）。

```bash
# 电量（睡前 / 醒后各一次，取差值）
ioreg -r -c AppleSmartBattery | grep -E "AppleRaw(Current|Max)Capacity"

# 事件计数（睡前 / 醒后各一次，取差值）
pmset -g log | grep -c "Entering Sleep"
pmset -g log | grep -c "Wake from"
pmset -g log | grep -c "DarkWake"
pmset -g log | grep -c "due to LID0"

# 测前基线设置 / 测后恢复
sudo pmset -a lidwake 0 womp 0 ttyskeepawake 0 proximitywake 0
sudo pmset -a lidwake 1 womp 1 ttyskeepawake 1

# 复核当前设置与断言
pmset -g
pmset -g assertions

# S0ix 驻留/blocker 与 iGPU 电源态
ioreg -lw0 | grep -iE "SLP_S0|S0ix|residency"
ioreg -lw0 -p IODeviceTree | grep -i "pc10"
ioreg -lw0 -r -c IOPCIDevice | grep -iE "46a6|pm="
```

仓库内 `scripts/` 提供了测前/测后采集与恢复脚本（睡眠实验相关），用法见脚本头部注释。

## 6. 经验教训

- `-btleadvoff` 会造成蓝牙控制器持久无法开启（`Address NULL`、`IntelBluetoothFirmware` probe 失败），热重启/删 NVRAM/冷启动均未立即恢复，**不可作为日常参数**。
- 测耗电必须在 GPU 正常加速态（WEX 0.9.0 + 对应二进制就位）下进行，否则数据不可比。
- 低电量段（<60%）掉电偏快，跨轮比较时要看起测电量，必要时同电量复测。
- 关掉某个 kext 前先确认它是否承担唤醒源（如 `S0ixStandby`、`DeepIdleInputWake`），否则会得到「省电但醒不来」的假象。
