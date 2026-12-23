# 第三方组件与致谢

本仓库的适配工作建立在大量开源项目之上。`EFI/OC/Kexts` 中的二进制均来自下列项目（或其分支）的构建产物，版权与许可归原作者所有，请遵守各自仓库的许可条款。

## OpenCore 生态（acidanthera）

| 组件 | 项目 |
|---|---|
| OpenCore 1.0.8 / OpenRuntime / OpenShell | [acidanthera/OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) |
| Lilu 1.7.2 | [acidanthera/Lilu](https://github.com/acidanthera/Lilu) |
| VirtualSMC 1.3.8（SMCProcessor / SMCBatteryManager） | [acidanthera/VirtualSMC](https://github.com/acidanthera/VirtualSMC) |
| NVMeFix 1.1.3 | [acidanthera/NVMeFix](https://github.com/acidanthera/NVMeFix) |
| RestrictEvents 1.1.6 | [acidanthera/RestrictEvents](https://github.com/acidanthera/RestrictEvents) |
| VoodooPS2Controller 2.3.7 | [acidanthera/VoodooPS2](https://github.com/acidanthera/VoodooPS2) |
| BrightnessKeys 1.0.3 | [acidanthera/BrightnessKeys](https://github.com/acidanthera/BrightnessKeys) |
| BlueToolFixup 2.7.2 | [acidanthera/BrcmPatchRAM](https://github.com/acidanthera/BrcmPatchRAM) |
| OpenHfsPlus.efi | [acidanthera/OcBinaryData](https://github.com/acidanthera/OcBinaryData) |

## 显卡

| 组件 | 项目 / 作者 |
|---|---|
| WhateverXe 0.9.0（jkbuha S0ix 补丁 + 本仓库合并的三星 OLED 补丁） | [b00t0x/WhateverXe](https://github.com/b00t0x/WhateverXe) |
| WhateverXe Graphics 0.4.6 | [b00t0x/WhateverXe-Graphics](https://github.com/b00t0x/WhateverXe-Graphics) |
| AMFIAnchor 0.1.2 + Injector | [b00t0x/AMFIAnchor](https://github.com/b00t0x/AMFIAnchor) |
| CpuTopologyRebuild 2.0.2（`org.b00t0x.CpuTopologyRebuild`） | b00t0x |

## 输入 / 触控

| 组件 | 项目 |
|---|---|
| VoodooI2C 2.9.1（含 VoodooGPIO / VoodooI2CServices / VoodooInput） | [VoodooI2C/VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) |
| VoodooI2CHID 2.9.1（本仓库施加 2 处二进制补丁） | 同上（VoodooI2C 组织） |
| VoodooGPIO TigerLakeLP 类 | 在本机自行补编（基于上游源码） |

## 音频

| 组件 | 项目 / 作者 |
|---|---|
| VoodooHDA_BL 3.7.1-alpha（含本仓库 TM2117 静音修复补丁） | [CloverHackyColor/VoodooHDA](https://github.com/CloverHackyColor/VoodooHDA) |
| TGLDmic（`com.labrouss.TGLDmic`，含 Alder Lake 支持） | [labrouss/TGLDmic](https://github.com/labrouss/TGLDmic)（BSD-3-Clause） |
| 内置 SOF 固件 `sof-adl.ri` | [thesofproject/sof](https://github.com/thesofproject/sof)（Intel 签名固件，按原许可分发） |

## 无线 / 蓝牙

| 组件 | 项目 |
|---|---|
| ForbiddenItlwm 0.8.0-alpha.1 | [retropineaple/ForbiddenItlwm](https://github.com/retropineaple/ForbiddenItlwm) |
| IntelBluetoothFirmware / IntelBTPatcher | [OpenIntelWireless/IntelBluetoothFirmware](https://github.com/OpenIntelWireless/IntelBluetoothFirmware) |
| BTLEAdvFixup 0.9.14 | 上游 Tahoe 兼容分支发布包（AirDrop 低功耗广播修复） |

## 电源 / 睡眠 / USB

| 组件 | 项目 / 作者 |
|---|---|
| S0ixStandby 0.10.11（`com.labrouss.S0ixStandby`） | labrouss（S0ix 睡眠方案） |
| DeepIdleInputWake 1.1.1（`com.agostino64.*`） | agostino64 |
| USBToolBox kext + UTBMap | [USBToolBox](https://github.com/USBToolBox/kext) |

## 工具

| 工具 | 项目 |
|---|---|
| GenSMBIOS | [corpnewt/GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) |
| ocvalidate / macserial | OpenCorePkg |
| ACPICA iasl | [acpica](https://www.acpica.org/) |
| USBToolBox（Windows 端口映射工具）【历史步骤：已在 Windows 阶段完成，单系统后无需再执行】 | [USBToolBox](https://github.com/USBToolBox/tool) |

## 特别说明

- 本仓库的 ACPI 结构参考了同机型开源项目 *Xiaomi-Book-Pro-14-2022-Hackintosh* 的思路（BSD-3-Clause），SSDT-EC 由 Acidanthera 样例改编。
- 所有改动与验证均在本机实机完成；如果上游作者希望调整本仓库的引用或分发方式，请提 Issue。
