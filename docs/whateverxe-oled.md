# WhateverXe 三星 OLED 内屏补丁（0.9.0-s0ix 合并版）

> 面板：三星 SDC416A / ATNA40YK05-0，2880×1800 eDP 1.4 OLED，90Hz
> 当前基线：WhateverXe **0.9.0** + jkbuha S0ix 补丁 + 三星 OLED 补丁（合并编译，RELEASE）
> 配套：WhateverXe Graphics 0.4.6 + AMFIAnchor 0.1.2（含 Injector）
> 产物：`EFI/OC/Kexts/WhateverXe.kext`（现役二进制 2,141,008 B，sha256 `6d4e31d507dfb768b51530ec6de11b02ae6e0678f1effaed1a5340d0a7c9e7bf`，在该合并版基础上另含 GPU 利用率上报；合并编译原产物为 2,140,344 B / `2f12a73b…`，无利用率上报）

## 为什么需要补丁

官方 WhateverXe（0.8.7 / 0.9.0）在这块 OLED 上无法点亮内屏：进度条约 1/4 处黑屏。原因是面板的 eDP 链路参数与背光控制方式不符合驱动假设：

- 面板上报非标准 `LINK_BW_SET`（0x00/0x01），真实速率在 `SUPPORTED_LINK_RATES`（DPCD 0x115 选表）里；
- 背光走 eDP AUX（Intel HDR caps，DPCD 0x340），不走传统 PWM；
- 冷启动需要一次 PPS off→on 周期才能点亮。

## 补丁内容

合并补丁：[patches/whateverxe-0.9.0-s0ix.patch](../patches/whateverxe-0.9.0-s0ix.patch)（对上游 WhateverXe 0.9.0 源码树的标准 unified diff，`patch -p1` 应用；覆盖 `WhateverXe/` 下 16 个文件）

### 三星 OLED 面板部分（0.9.0 适配）

| 文件 | 改动 |
|---|---|
| `kern_display13_panel.hpp` | `State` 增加 `auxProbed` / OLED 相关字段 |
| `kern_edp_aux_backlight.hpp` | `Caps` 增加 `intelHdr`；读 DPCD 0x340 HDR caps，0x344/0x354 控制亮度 |
| `kern_xe.cpp` / `kern_xe.hpp` | `display13PanelBrightness` 探测 AUX 背光；`wrapDisplay13PanelPower` 增加 `bootPanelResetDone`（启动时 PPS off→on）；`wrapDisplay13ReadAUX` 在固件留 `LINK_BW_SET=01` 时按 eDP rate table 重映射 |
| `kern_display13_framebuffer_power.inc` | 面板电源/背光初始化调用链适配 |

### jkbuha S0ix 分支部分

- 新增 `kern_display13_dc9_pwroff.hpp`：`-wex-d13-dc9-pwroff` Display13 Deep Idle 电源井拆除 + eDP 唤醒恢复（对齐 XE-EDPWAKE / i915 顺序）；
- 新增 `kern_display13_resume_park.hpp`、`kern_display13_scanout_readout.hpp`、`kern_tgl_context_owners.hpp`、`kern_tgl_encode_guard.hpp`、`kern_tgl_orphan_stamp.hpp`、`kern_tgl_reset_trace.hpp`；
- 修改 `kern_tgl_csb.hpp`、`kern_tgl_host_irq.inc`、`kern_tgl_recovery.hpp`、`kern_host.cpp`：CSB resync（`-wex-s0-csb-resync`）、TGL host IRQ 观测（`installTGLHostObservation` + `tglCSBRecheckPublish`）、恢复与复位追踪。

### 合并要点（0.9.0 ↔ S0ix fork）

- handoff receiver 取 0.9.0 `currentRate`；
- TC 安装块保留 0.9.0 AltBoot/Training/LidProbe + fork 的 audio/early-wells 调用；
- `wrapDisplay13ReadAUX` 保留 0.9.0 OLED `LINK_BW` 逻辑；
- host IRQ 采用 0.9.0 `installTGLHostObservation` 并补 `tglCSBRecheckPublish(orgTGLHostSWInterrupt)`；
- `-wex-noccs` 抽成 noinline 辅助函数使栈帧 ≤256。

打完补丁后：内屏可点亮、亮度可调（SSDT-PNLF + BrightnessKeys）；配合 S0ix 参数与 S0ixStandby 睡眠/唤醒正常。验证通过的 S0ix 属性（`scripts/wex090-s0ix-status.sh`）：`WEXDisplay13DC9PwrOffReady / TGLCSBRecheckReady / TGLHostObservationRouted / WEXPanelTimingReady / XELPVideoIRQReady / WhateverXeForceWakeIRQProtected` 均为 Yes。

历史 0.8.7 版补丁保留在 [patches/samsung-oled.patch](../patches/samsung-oled.patch)，对应旧 EFI 备份可回滚（`scripts/rollback-wex087.sh`）。

## 构建方式

1. 获取 WhateverXe 0.9.0 源码（含 `MacKernelSDK`、`tools/build.py`）；
2. 在源码根目录应用合并补丁：`patch -p1 < patches/whateverxe-0.9.0-s0ix.patch`；
3. 编译 RELEASE：`python3 tools/build.py --release`（或 Xcode 工程），产物 `build/RELEASE/WhateverXe.kext`；
4. 替换 EFI 中 `EFI/OC/Kexts/WhateverXe.kext`（需 ad-hoc 签名，构建脚本已处理）。

历史 0.8.7 版本曾用 Debian VM 交叉编译（clang-17 + 自编 ld64 957 + `__cxa_atexit` stub）；0.9.0-s0ix 合并版在本机 macOS 工具链编译。注意：**本机 DEBUG 构建会在图形初始化阶段黑屏**（上游预编译与自编译均复现，与调试参数无关），调试日志路线不可用。

## 版本配对与注意

- **WhateverXe 必须与 WhateverXe Graphics 配对**：0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6。
- 本仓库 EFI 中的 `WhateverXe.kext` 为 **0.9.0-s0ix 合并版 + GPU 利用率上报**（`6d4e31d5` 二进制；该项目上游无对应源码）。
- 补丁解决的是"点亮内屏"；登录界面绿条是独立的 HEVC 4:4:4 → Metal 采样问题，见 [login-greenbar.md](login-greenbar.md)（换 4:2:0 镜像解决，不依赖驱动补丁）。
- 换其他面板的机器时补丁可能不适用，甚至黑屏——请先保留可启动 U 盘。
