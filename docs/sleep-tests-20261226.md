# 睡眠耗电测试数据包与实测摘要（2026-12-26）

对应完整结论见 [睡眠专题](sleep.md)。本文是 T0–T4 原始采样与测量口径的索引，便于复核数据。

> 完整原始采样（41 文件 / 20 MB，含逐秒 `battery.csv` 与 `iorep.tsv`）保存在本地共享盘 `03_交付物/TM2117-hackintosh/sleep-tests-20261226/`，不随仓库发布；本文只收录可复现的口径与结论摘要。

## 一、测试项与原始文件索引

| 测试项 | 目录 / 文件 | 内容 |
|---|---|---|
| T0a 亮屏空闲 10 min | `results/20261226-074920-T0a-bright/` | `battery.csv`、`iorep.tsv`、`context-before/after.txt` |
| T0b 熄屏空闲 10 min | `results/20261226-075927-T0b-displayoff/` | 尾部发生 `IGAccelDisplayPipe` 停摆 → WindowServer 看门狗挂死 |
| T3 电池 S4 合盖 15.5 min | `results/20261226-081922-T3-s4/` | 按电源键唤醒成功，锁屏输密码 |
| T4b `s0ixfn=0x198` 合盖 227 s + 128 s | `results/20261226-090741-T4b-s0ixfn/` | 中间 LID0 DarkWake，判据全 0，无效 |
| 实时汇总 | `results/STATUS.txt` | T0/T1 实时日志 |
| 实验基线 | `t4-baseline.txt` | 现役 boot-args 与电池 pmset |
| 免 root 读数工具 | `iorep` / `iorep.c` | 读 `pmtelemetry` IOReport 通道：RAPL 功率、每核 C 状态驻留、PCH IP 计数器 |
| 采样与分析脚本 | `battery.sh`、`awake.sh`、`T0T1.sh`、`lidwait.sh`、`analyze.py` | 电池原始容量/电压/SMBus 电流采样与分析 |
| 引导与单变量脚本 | `run-T0T3.sh`、`run-T2T3.sh`、`run-T3.sh`、`T4.sh` | 交互式引导与 ESP `config.plist` 自动备份/恢复 |
| 通道清单 | `ref/pmtelemetry-channels.txt` | pmtelemetry 通道列表 |

## 二、关键测量口径（不校准会差 4 倍）

1. **RAPL 能量单位**：本机 `MSR_IA32_*_ENERGY_STATUS` 是 **1/2^16 J（15.259 µJ/计数）**，不是常见的 1/2^14；按旧单位会虚报约 4 倍（24 W vs 6.6 W）。
2. **SMBus 电流**：`AppleSmartBattery` 的 `Amperage` 单位是 **1/8 mA**，拔电瞬间可能出现 64 位无符号回绕，需按有符号转换。
3. **电池容量**：满充 9328 mAh × 7.7 V ≈ **71.83 Wh**；`AppleRawCurrentCapacity` 在满充附近会漂移，唤醒后高负载也会污染容量差。
4. **Deep Idle Halt 下 RAPL 不覆盖整机**：T4b 跨睡眠窗口按 RAPL 算 1.99/2.09 W，但同期电池 raw 差对应 10.8–12.4 W 且机身发热——**判整机功耗以长时电池容量差与发热为准**。
5. 功率换算：14–17%/h 对应约 **10–12 W**（旧文档「5.5–6.5 W」是按约 40 Wh 误算）；短时窗口以「总掉电 % + 折算每小时 %/h」双口径书写。

## 三、结论速览

- **S4 兜底（已落地）**：AC 与电池统一 `hibernatemode 25, standby 1`，合盖 /  菜单睡眠 / 电源键短按 / 空闲自动睡眠四条路径均走 S4，无黑屏挂死；唤醒统一按电源键 → 锁屏输密码 → 十几秒恢复。
  - 12-23 干净基线：9.4 min −4 raw，总掉电 **0.04%**，折合约 0.27%/h（约 0.2 W）。
  - 10:05–11:41 真实长时合盖：95 min 19 s 无任何 Wake/DarkWake/Deep Idle，9328 → 9304 mAh（**−24 mAh / −0.26%**，含开机后约 2 min 负载与满充附近漂移），折合约 **0.16%/h、约 0.12 W**；`kern.boottime` 更新、`sleepimage` 重建、`ShutdownCause 5` 完整，无新崩溃。
- **Deep Idle / 真 S0ix**：封装 C2–C10 全 0%、SLP_S0 0、GT 常驻 C0、DC5/DC6 从未进入；T4a `cstates=0x1ff`、T4b `s0ixfn=0x198` 与 2026-12 全网社区方案均无效，无现成解。
- **Windows 对照**：原生 Modern Standby（S0ix/DRIPS），连 Wi‑Fi 0.758 W / 1.05%/h（DRIPS 90.5%）、飞行 0.415 W / 0.578%/h（95.5%）。
- **T0b 挂死上游对照**：WhateverXe #252 的 Display13 `IOWorkLoop` gate 单次抢锁竞态与本机机制高度同构（未证实同一 bug）；补丁基于 0.8.6/0.8.7，只修唤醒挂死、不修 S0ix 与耗电，本机 0.9.0-s0ix 未移植。
