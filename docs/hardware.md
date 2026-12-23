# 硬件清单

> 数据来源：Windows 实采（WMI/注册表采集脚本 [tools/Get-HardwareProfile.ps1](../tools/Get-HardwareProfile.ps1)；历史采集，单系统后无需更新）+ macOS 运行时核对。

## 系统 / 主板 / BIOS

| 项目 | 值 |
|---|---|
| 制造商 / 型号 | TIMI / Xiaomi Book Pro 14 2022 |
| 主板 | TM2117（V24F1） |
| BIOS | XMAAD4B0P1717（INSYDE，2022/12/13） |
| SMBIOS 标识 | `XMCC__` / `XMCC2117`（ACPI OEM ID） |
| 内存 | 16 GB LPDDR5 板载（板载不可更换） |
| 原系统 | Windows 11（已删除，现为 macOS 单系统） |

## 核心部件

| 部件 | 型号 / ID | 备注 |
|---|---|---|
| CPU | Intel Core i5-1240P（4P+8E / 12 核 16 线程，Alder Lake-P） | family 6 model 0x9A |
| 核显 | Intel Iris Xe `8086:46A6`（SUBSYS 21171D72） | 无独显 |
| 屏幕 | 三星 SDC416A / ATNA40YK05-0 | 2880×1800 OLED，EDID 1.4，90Hz |
| 声卡（HDA） | Senary CX11880 `14F1:1F86` | 扬声器 + 3.5mm 耳麦 |
| 声卡（SST） | Intel 智音 `8086:51C8`（蓝牙 AE30 / USB 音频 AE50 / **数字麦克风 AE20**） | 内置麦在 SST 上，不在 CX11880 |
| 网卡 | Intel AX211 `8086:51F0` | Wi-Fi 6E 硬件；macOS 下 ForbiddenItlwm + `itlwm_he=1`：PHY 显示 802.11a/n/ac/ax，无 6GHz |
| 蓝牙 | USB `8087:0033`（AX211 集成） | |
| 存储 | KIOXIA KBG50ZNV512G 512GB | NVMe，固件 ANXA0103 |
| 触摸板 | Goodix GXT7863 | I2C HID，`\_SB.PC00.I2C0.TPD0`（地址 0x2C） |
| 触摸屏 | Goodix GXTP7936 | I2C HID，`\_SB.PC00.I2C1.TPL1` |
| 摄像头 | XiaoMi WebCam（SunplusIT，UVC） | |
| 指纹 | Goodix FingerPrint（USB） | macOS 无驱动 |

## PCI 设备（摘录）

| 设备 | Vendor:Device |
|---|---|
| Host Bridge / DRAM | 8086:4621 |
| Iris Xe Graphics | 8086:46A6 |
| LPC Controller | 8086:5182 |
| SMBus / SPI | 8086:51A3 / 8086:51A4 |
| 智音技术总线（SST） | 8086:51C8 |
| I2C Host（触摸屏） | 8086:51E8 |
| I2C Host（触摸板） | 8086:51E9 |
| Wi-Fi 6E AX211 | 8086:51F0 |
| NVMe 控制器 | 1E0F:000C |

## 对黑苹果的意义

- **核显**：`46A6` 属 Alder Lake-P，需 WhateverXe + WhateverXe Graphics（配 AMFIAnchor），且 OLED 内屏需要面板补丁（当前 0.9.0 + S0ix + OLED 合并补丁，见 [docs/whateverxe-oled.md](whateverxe-oled.md)）。
- **声卡**：CX11880 走 VoodooHDA 出扬声器；内置麦是 SST DMIC，必须用 TGLDmic 独立驱动（见 [docs/internal-mic.md](internal-mic.md)）。
- **触摸板**：DSDT 里 `_CRS` 带一条实际未接通的 APIC 中断（pin 0x20），原生 VoodooI2C 会误判为中断模式导致无输入；本机用「SSDT 新增 GpioInt + 自编译 VoodooGPIO（TigerLakeLP）+ VoodooI2CHID 补丁」解决，强制轮询为备用路线（见 [docs/touchpad-i2c-polling.md](touchpad-i2c-polling.md)）。
- **触摸屏**：`TPL1` 无中断资源，走轮询；实测可用且支持手势（见 [troubleshooting](troubleshooting.md#9-触摸屏状态与热重启)）。
- **无线**：AX211 蓝牙走 IntelBluetoothFirmware；Wi-Fi 走 ForbiddenItlwm（`itlwm_he=1` 开启 HE PHY，无 6GHz）。
