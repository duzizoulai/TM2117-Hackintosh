# TGLDmic HAL 插件（内置麦克风）

内置麦克风驱动分两部分：

1. **TGLDmic.kext**（内核驱动）→ 已在 `EFI/OC/Kexts/`，随 OpenCore 注入（Kernel → Add，boot-arg `-tgldmic`）
2. **TGLDmic.driver**（Core Audio HAL 插件）→ 本目录，需手动安装到系统

## 安装（三选一，推荐 A）

```bash
# 方式 A：pkg 安装器（走系统 installd 服务提权）
sudo installer -pkg TGLDmic-driver-component.pkg -target /

# 方式 B：手动复制（需 SIP 允许写入 /Library，通常被拒）
sudo cp -R TGLDmic.driver /Library/Audio/Plug-Ins/HAL/
sudo chown -R root:wheel /Library/Audio/Plug-Ins/HAL/TGLDmic.driver

# 方式 C：脚本（内含 kext 版本与接口预检）
sudo bash install-hal.sh
```

安装后重启 Core Audio：

```bash
sudo killall coreaudiod
```

然后在 系统设置 → 声音 → 输入 选择 **Internal Microphone (TGLDmic)**。

> ⚠️ 装到用户级 `~/Library/Audio/Plug-Ins/HAL/` 无效——coreaudiod 只扫描系统级目录。

## 前提

- `config.plist` 的 `Kernel → Add` 已包含 `TGLDmic.kext`；
- boot-args 已含 `-tgldmic`；
- 重启后用 `ioreg -r -c TGLDmic -d 1 -w0 | grep TGLDmicPhase` 确认 `Phase = 4`（`OK FW_READY`）。

详细原理与排障见 [docs/internal-mic.md](../../docs/internal-mic.md)。
