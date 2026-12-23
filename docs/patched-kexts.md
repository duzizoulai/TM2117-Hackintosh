# 二进制补丁总表

本项目对第三方驱动、系统扩展与应用的所有二进制补丁都在此表登记。补丁一律为**等长改写**（`Contents/MacOS/<名字>` 或 framework 主二进制按文件偏移原地改字节），不改变文件大小、不重排符号表。

> 驱动升级后偏移会变，不能照抄偏移值，需按 [touchpad-i2c-polling.md](touchpad-i2c-polling.md) 与本文的定位思路重新查找。改完 kext 需确认签名（ad-hoc）与 `ocvalidate` 结果。

| 对象 | 版本 | 补丁内容 | 随仓库发布二进制 | 验证方法 |
|---|---|---|---|---|
| `VoodooI2C.kext`（补丁 1/2） | 2.9.1 | `VoodooI2CDeviceNub::validateAPICInterrupt()`（偏移 `0x286C`）与 `VoodooI2CDeviceNub::getInterruptType(int,int*)`（偏移 `0x2980`）分别改写为 `mov eax, kIOReturnUnsupported; ret`（6 字节 `B8 C7 02 00 E0 C3`）。作用是让驱动不再把 DSDT 里那条未接通的 APIC 中断判为可用，并让 HID 侧的 `interruptEventSource` 创建失败，从而落入轮询路径；**两处缺一不可** | 否，仅文档说明（EFI 内为与自编译 VoodooGPIO 配套的成品二进制，未单独发布补丁包与重打脚本） | `ioreg -r -c VoodooI2C -l -w0 \| grep -i 'Interrupt Mode'`；触控板可移动、点击、双指滚动 |
| `VoodooI2CHID.kext`（补丁 3） | 2.9.1 | `INTERRUPT_SIMULATOR_TIMEOUT_BUSY` 立即数两处（`0x7950`、`0x7997`）由 `02`（2ms）改为 `07`（7ms），配合原有 `IOSleep(1)` 使轮询周期 ≈8ms，与 GXT7863 的 ReportInterval（8000µs）对齐，减少读到半帧导致的漂移 | 否，仅文档说明（EFI 内 `813631b5…` 即补丁后成品，未提供重打脚本） | 触控板移动是否平滑、有无光标漂移；长按拖动不丢帧 |
| `VoodooI2CHID.kext`（补丁 4） | 2.9.1 | `getInputReport()` 内 `readI2C` 返回后插入本地判断桩：`0x6C1D` 改为 `jmp 0x2A56; nop; nop`，在 `0x2A56` 代码洞判断返回值，失败时把长度字段清零走 0 长度分支丢弃脏数据。**保留 `0x6C18` 的 `call readI2C` 与其外部重定位**，桩内不得含任何 `call` | 否，仅文档说明（同上） | I2C 读取偶发失败时光标不再"毫无规律瞬移"；`log show` 无相关崩溃 |
| `VoodooHDA_BL.kext` | 3.7.1-alpha（mute fix） | 源码补丁见 `patches/voodoohda-mute-fix/`：新增 `mMuted` 记录静音状态，静音期间音量恢复保持 `SOUND_MIXER_PCM=0`；`mEnableVolumeChangeFix` 全 mixer 循环与 `mEnableMuteFix` 的 PCM 路径限定只在输出引擎（`ossDev == SOUND_MIXER_VOLUME`）执行；构造函数显式初始化缓存状态。解决重启后静音被音量恢复覆盖 | **是**（`EFI/OC/Kexts/VoodooHDA_BL.kext`，631,168 B，sha256 `2520fb9185ae2598e5d5ed6931d444ffd2e7cd0e3c8bda9a7f2710de60879e29`） | 静音 70% 播 440Hz：幅度 0.0018（静音）→ 取消静音 0.51（有声）；重启后仍保持静音 |
| `WhateverXe.kext` | 0.9.0-utilization | 在 0.9.0 + S0ix + 三星 OLED 合并版基础上补齐 GPU 利用率上报：二进制内含 `TGLUtilizationSample` / `TGLUtilizationStatsReady` 与 `Device Utilization %` 键，S0ix/OLED 属性全部保留。二进制 2,141,008 B（旧版 `2f12a73b` 为 2,140,344 B、无上报）；**上游无对应源码**，只能整二进制替换 | **是**（`EFI/OC/Kexts/WhateverXe.kext`，sha256 `6d4e31d507dfb768b51530ec6de11b02ae6e0678f1effaed1a5340d0a7c9e7bf`） | `ioreg -lw0 -r -c IntelAccelerator \| grep 'Device Utilization %'` 有实时值；`kmutil showloaded \| grep -i WhateverXe` 版本正确；Stats GPU 面板出数 |
| `SMCBatteryManager.kext` | 1.3.8 | 三处等长补丁（x86_64 slice 起点 `0x2000`）：`0x88e` `ff9148010000`→`31c090909090`（`_BIX` CycleCount 读取置 0）；`0xc43` `7335`→`eb35`（`jae`→`jmp`，禁用设计容量/满充容量强制交换）；`0xc96` `740c`→`eb00`（`_BIF` 回退路径 cycle 固定 0）。补丁版 sha256 `d8b5ddfb105f41cd00da14220959c434e1e012958548ed9379c56ed6a1d71ba0` | 否，仅文档说明（仓库 `EFI/OC/Kexts` 内为原版 `2f0b3525…`，需要者按上表偏移自行打补丁） | 重启后 `ioreg -r -c AppleSmartBattery` 应为 `CycleCount=0`、`DesignCapacity=9090`、`Full Charge Capacity=9328`、Condition Normal |
| Stats `GPU.framework` | Stats 3.1.4 | 把键名 `In use system memory` 换成 `gartUsedBytes`，并**同时修改长度常量**：该键是 Swift 编译期字符串字面量，长度硬编码为 `0x14`(20)（x86_64 `movabsq $0xD000000000000014,%rdi`，fat offset `91056`；arm64 `mov x0,#0x14` + `movk x0,#0xd000,lsl#48`），**只换字符串会得到带 7 个 NUL 的键名、查字典得 nil → n/a**；须把两处常量改为 `0x0d`(13) 并覆盖 x86_64 + arm64 双切片，再 ad-hoc 重签 framework 与外层 app（`SMC.Helper` 保持官方签名），并设 `update-interval=Never` 关闭内置更新器。原因：Stats 读 `PerformanceStatistics["In use system memory"]`，而 `IntelAccelerator` 只发布 `gartUsedBytes`。脚本见 `scripts/patch-stats-gpu-memory.sh` | 否，仅文档说明（仓库不随附被打补丁的 app 二进制） | Stats GPU 面板「内存占用 / 内存使用历史」出数（实测约 518 MB）；`strings GPU.framework/Versions/A/GPU \| grep gartUsedBytes` 可查到键名。**Stats 升级会覆盖补丁，需重跑脚本** |

## 备注

- 上表 7 行覆盖 6 个 kext（VoodooI2C、VoodooI2CHID 两处、VoodooHDA_BL、WhateverXe、SMCBatteryManager）与 1 个应用 framework（Stats `GPU.framework`）；触控的 4 处补丁分属 VoodooI2C（补丁 1/2）与 VoodooI2CHID（补丁 3/4）。
- 触控板的实际中断形态由 ACPI 与 GPIO 方案共同决定：`ACPI/SSDT-TM2117-TPD0-GPIO.dsl` 提供 GpioInt 映射、VoodooGPIO（TigerLakeLP）为中继，运行态 `Interrupt Mode=GPIO`（`gpioIRQ=8 / gpioPin=8`）；触摸屏 TPL1 无中断资源，按设计走轮询（`force-polling`）。
- 除 `VoodooHDA_BL` 与 `WhateverXe` 外，其余补丁件都不随仓库发布成品二进制；仓库只提供说明与定位方法，避免与上游分发方式冲突。
- VoodooI2C 升级后必须重打补丁，否则触控板可能完全无输入；重新定位方法（`nm -m` 取符号地址、`otool -l` 取 `__TEXT,__text` 的 `vmaddr`/`fileoff` 换算文件偏移、`otool -tV` 反汇编找立即数与代码洞）见 [touchpad-i2c-polling.md](touchpad-i2c-polling.md)。
