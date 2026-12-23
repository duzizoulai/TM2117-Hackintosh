# 内置麦克风（TGLDmic）方案

## 硬件事实

这台机器的内置麦克风是 **Intel 智音数字麦克风（SST DMIC，`8086:51C8` / DEV_AE20）**，挂在 Smart Sound DSP 上，**不在** Senary CX11880（`14F1:1F86`）这个 HDA codec 上。

- VoodooHDA / AppleALC 只能驱动 CX11880（扬声器 + 3.5mm 耳麦），管不到 SST DMIC；
- macOS Tahoe 26 已无 AppleHDA，AppleALC 不可用；
- 因此 CX11880 上无论怎么改 NodesToPatch，内置麦都不会有声（其输入 pin 本就未连接）。

## 解决方案：TGLDmic

[TGLDmic](https://github.com/labrouss/TGLDmic)（含 Alder Lake 支持的分支，BSD-3-Clause）：把 Intel 官方签名的 SOF 固件（`sof-adl.ri`）加载进 DSP，复放 Linux 的 IPC 序列建立 DMIC 采集管线，再通过 Core Audio HAL 插件暴露成标准输入设备。

架构：

```
应用 → Core Audio → TGLDmic.driver (HAL 插件) → TGLDmic.kext → Smart Sound DSP (SOF) → PDM 麦克风
```

两部分：

| 组件 | 位置 | 安装方式 |
|---|---|---|
| `TGLDmic.kext`（内核驱动） | `EFI/OC/Kexts/` | 随 OpenCore 注入（Kernel → Add，boot-arg `-tgldmic`） |
| `TGLDmic.driver`（HAL 插件） | `tools/TGLDmic-HAL/` | **必须装到系统级** `/Library/Audio/Plug-Ins/HAL/` |

## 安装 HAL 插件

```bash
# 方式一：pkg 安装器（推荐，走系统 installd 提权）
sudo installer -pkg tools/TGLDmic-HAL/TGLDmic-driver-component.pkg -target /
sudo killall coreaudiod

# 方式二：脚本
sudo bash tools/TGLDmic-HAL/install-hal.sh
```

> ⚠️ 装到用户级 `~/Library/Audio/Plug-Ins/HAL/` **无效**——coreaudiod 只扫描系统级目录。手动复制到 `/Library` 会被 SIP 拒绝（os error 13），所以要用 pkg 安装器。

安装后在 系统设置 → 声音 → 输入 选择 **Internal Microphone (TGLDmic)**。

## 验证

```bash
# 1) 内核驱动状态：BootResult = "OK FW_READY"，TGLDmicPhase = 4
ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'

# 2) 系统音频设备列表里出现 Internal Microphone (TGLDmic)
system_profiler SPAudioDataType | grep -A3 TGLDmic

# 3) 录音实测（QuickTime / 语音备忘录），或使用上游 tgldmic-probe
```

本机实测：5 秒采集 240000 帧，4 通道均有信号（ch0/1 peak -16 dBFS，ch2/3 peak -12 dBFS）。

## 共存说明

- TGLDmic 与 VoodooHDA 可并行：扬声器、3.5mm 耳麦仍由 VoodooHDA 提供，内置麦走 TGLDmic。
- 默认输入设备可在 系统设置 → 声音 里切换。

## 卸载

```bash
sudo rm -rf /Library/Audio/Plug-Ins/HAL/TGLDmic.driver
sudo killall coreaudiod
# 再从 config.plist 移除 TGLDmic.kext 与 boot-arg -tgldmic
```

## 已知小瑕疵

- 内核里报的驱动版本（0.5.0）与 Info.plist（0.6.0）不一致，是源码硬编码，接口版本一致，不影响功能。
- 驱动仅在录音时给 DSP 上电（约 120ms 启动），空闲时不占电。
- 若系统升级后麦克风消失：先重装 HAL 插件并重启 coreaudiod，再核对 `-tgldmic` 是否仍生效。
