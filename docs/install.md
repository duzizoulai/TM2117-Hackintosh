# 全新安装指南

> 适用：Xiaomi Book Pro 14 2022（TM2117）/ i5-1240P / 16G / 三星 OLED 内屏
> 目标系统：macOS Tahoe 26.7.4（25G424 / 25G429）· OpenCore 1.0.8 · SMBIOS `MacBookPro16,1`
> 顺序：制作 U 盘 → 安装 → 首次进桌面（装 Graphics pkg、写内置 ESP、开 LoginWP）→ 验收
> 更细的整盘重装逐步操作（含 Windows 侧写盘、每次重启选哪一项）见 [reinstall.md](reinstall.md)。

## 0. 准备

- 一台 Mac（任意可运行最新系统的 Mac）用于制作安装 U 盘。
- 一个 ≥ 32 GB U 盘（数据会被清空）。
- **先备份原系统**（本机现为 macOS 单系统，整盘重装会清空硬盘）。
- 重要：**保留一个能启动的备用 U 盘**，改 EFI 后若引导失败可用它回退。
- 从上游下载 **WhateverXe Graphics 0.4.6** 的 pkg（[b00t0x/WhateverXe-Graphics Releases](https://github.com/b00t0x/WhateverXe-Graphics/releases)）。本仓库不分发该 pkg，但首次进桌面必须安装，否则核显只有 19 MB、无 Metal。

## 1. 获取 macOS 安装器（不提供镜像）

使用 Apple 官方渠道获取 `Install macOS Tahoe.app`：

```bash
# 方式一：softwareupdate 下载完整安装器
softwareupdate --fetch-full-installer --full-installer-version 26.7.4
# 方式二：App Store 搜索 macOS Tahoe 下载
```

本仓库**不分发**安装镜像。校验安装器完整性请参考 Apple 官方说明。

## 2. 生成你自己的 SMBIOS 三码（必须）

本仓库 `EFI/OC/config.plist` 的 `PlatformInfo → Generic` 中以下字段已清空：

```xml
<key>MLB</key><string></string>
<key>SystemSerialNumber</key><string></string>
<key>SystemUUID</key><string></string>
<key>ROM</key><data></data>
```

用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 生成 `MacBookPro16,1` 的三码后填入。`ROM` 一般填本机网卡 MAC（6 字节）或随机 6 字节。

> 留空时 OpenCore 只能生成一个无法用于 iCloud / iMessage / App Store 购买的临时身份。
> 首次填入三码后，建议在 OpenCore 菜单中选择 Reset NVRAM 一次。
> 三码属于个人凭据，不要写进截图、日志或公开仓库。

## 3. 制作 U 盘并替换 EFI

```bash
# 1) 制作安装盘（MyVolume 换成你的 U 盘卷名）
sudo /Applications/Install\ macOS\ Tahoe.app/Contents/Resources/createinstallmedia \
     --volume /Volumes/MyVolume --nointeraction

# 2) 挂载 U 盘 EFI 分区，替换为仓库中的 EFI
diskutil list            # 找到 U 盘对应的 diskX
diskutil mount diskXs1
rm -rf /Volumes/EFI/EFI
cp -R /path/to/repo/EFI /Volumes/EFI/
find /Volumes/EFI/EFI -name "._*" -delete   # 清理 AppleDouble 残留

# 3) 覆盖为安装期配置（带 -v 与 panic 停屏，便于定位卡住的阶段）
cp /path/to/repo/EFI-install/config.plist /Volumes/EFI/EFI/OC/config.plist
find /Volumes/EFI/EFI -name "._*" -delete   # 覆盖后再清一次
```

安装期配置与日常版 `EFI/OC/config.plist` 只有 6 处差异（boot-args 追加 ` -v keepsyms=1 debug=0x100`、`ShowPicker=true`、`Timeout=10`、`HideAuxiliary=false`、`SysReport=false`、`PanicNoKextDump=false`），详见 [EFI-install/README.md](../EFI-install/README.md)。两份 config 的三码都是空值，第 2 步生成后要各填一次。系统稳定后把 `EFI/OC/config.plist` 换回内置 ESP。

校验结构（不要套娃成 `EFI/EFI`）：

```bash
ls /Volumes/EFI/EFI/BOOT/BOOTx64.efi
ls /Volumes/EFI/EFI/OC/Kexts | wc -l        # 25
ls /Volumes/EFI/EFI/OC/ACPI/*.aml | wc -l   # 10
```

## 4. BIOS 设置（开机按 F2）

- 关闭 **Secure Boot**（本机 BIOS 里唯一需要改的项）
- 本机 BIOS **没有** VT-d、Fast Boot、SATA/存储模式（AHCI）的对应设置项，无法调整：VT-d 由 config 里的 `DisableIoMapper` 兜底，本机为 NVMe 存储，不涉及 SATA 模式
- 启动顺序把 U 盘放第一，或开机按 **F12** 选 U 盘
- BIOS 启动项列表中如有残留的 Windows Boot Manager 可删除（本机现为 macOS 单系统）

## 5. 安装 macOS

1. U 盘启动进入 OpenCore 菜单，选择 Install macOS Tahoe。
2. 进入磁盘工具，把目标分区抹为 **APFS（GUID 分区图）**（本机为 macOS 单系统，整盘抹掉即可）。
3. 安装过程会自动重启 2~3 次，**每次都从 U 盘 OpenCore 引导**，选择磁盘上的安装项继续：

   | 重启时机 | 在 OpenCore 菜单里选 |
   |---|---|
   | 第 1 次自动重启后 | 内置盘上的 `macOS Installer` |
   | 第 2 次自动重启后 | 仍选 `macOS Installer`（若没有则选 `Macintosh HD`） |
   | 再次重启 | `Macintosh HD`（进入系统设置助理） |

4. 设置助理：简体中文 → 地区 → 不传输信息 → 暂不登录 Apple ID → 不启用 Siri/定位/分析 → 创建英文名账户 → 进入桌面（不要开 FileVault）。

## 6. 首次进入桌面（按 6.1 → 6.6 顺序做）

> 本节命令均在本机 macOS 上执行。提权可用 `sudo`，也可用 `osascript -e 'do shell script "..." with administrator privileges'` 弹系统授权框；**不要把管理员密码写进脚本、日志或文档**。

### 6.1 先静置观察（P0）

全新系统进桌面后先静置 15 分钟不要操作，确认没有「进系统 30–60 秒自动重启」或 panic 屏。安装版 config 带 `-v keepsyms=1 debug=0x100` 时 panic 会停在屏幕，可拍照留证（末屏 + `Kernel Extensions in backtrace` 段）。

### 6.2 补装 WhateverXe Graphics 0.4.6（必做，核显加速）

`WhateverXe.kext` 只是内核侧插件，核显要拿到 Metal 加速还需要系统侧安装配套的 **WhateverXe Graphics 0.4.6**（`/Library/Extensions` 下的 `AppleIntelTGLCompat` + `AppleIntelTGLGraphics / Framebuffer` 与 AuxKC）。整盘抹掉重装后这些系统扩展为空，症状是「关于本机」显卡显存只显示 **19 MB**、无 Metal、桌面全程卡顿。

```bash
# 从上游下载后安装（约 95 MB，本仓库不分发）
sudo installer -pkg WhateverXe-Graphics-0.4.6.pkg -target /
sudo reboot
```

版本必须与 `WhateverXe` 配对（0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6）。重启后核显应恢复 **1536 MB 动态显存 + Metal 2**：

```bash
system_profiler SPDisplaysDataType | grep -E "Chipset|Chipset Model|Metal|VRAM|Resolution"
kmutil showloaded --list-only | grep -i -E "WhateverXe|AppleIntelTGL"
```

### 6.3 把 EFI 写入内置硬盘 ESP（必做，否则拔 U 盘无法启动）

同一份 EFI 只是换存放位置。内置盘 EFI 分区一般是 `disk0s1`（FAT32，约 200 MB），先用 `diskutil list` 核对设备号。

```bash
diskutil list                                   # 确认内置盘 EFI 分区标识
sudo dd if=/dev/disk0s1 of=~/efi-backups/esp-before.img bs=1m   # 可选：整分区镜像备份
diskutil mount disk0s1                          # 挂载点 /Volumes/EFI
sudo rm -rf /Volumes/EFI/EFI
sudo cp -R /Volumes/<U盘EFI挂载点>/EFI /Volumes/EFI/
find /Volumes/EFI/EFI -name "._*" -delete       # 清 SMB/外置盘拷贝产生的 AppleDouble

# 校验
ls /Volumes/EFI/EFI/BOOT/BOOTx64.efi /Volumes/EFI/EFI/OC/config.plist
ls /Volumes/EFI/EFI/OC/Kexts | wc -l            # 25
ls /Volumes/EFI/EFI/OC/ACPI/*.aml | wc -l      # 10
xattr -d com.apple.quarantine /Volumes/EFI/EFI/OC/config.plist 2>/dev/null
ocvalidate /Volumes/EFI/EFI/OC/config.plist     # 0 issue（与 OpenCore 同版本）
diskutil unmount /Volumes/EFI
```

> 两个 ESP 的挂载点都会叫 `/Volumes/EFI`，不能同时挂载：先把 U 盘那份拷到桌面暂存，卸载后再挂内置 ESP；拷完立即清 `._*`，覆盖 `config.plist` 之后会再生成一个，需再清一次。
> U 盘里的 EFI **保持原样不要改**，留作急救/重装盘。

改完关机、拔 U 盘、开机按 F12 选内置硬盘的 UEFI 项，能进 OpenCore 并启动 `Macintosh HD` 即生效。

### 6.4 修复登录界面绿条（可选，推荐）

绿条根因是系统默认壁纸 HEVC 4:4:4 在本机 Metal/CoreImage 下的色度采样错误。先运行生成脚本，从系统壁纸重编码出同画面的 4:2:0 素材：

```bash
bash scripts/make-loginwp-assets.sh          # 默认输出到 ./loginwp-assets/
```

| 文件 | 说明 |
|---|---|
| `loginwp-assets/DefaultAerial.heic` | 4:2:0 HEIC（约 786 KB），登录界面实际使用的文件 |
| `loginwp-assets/DefaultAerial.jpg` | 同画面 JPEG（约 1.3 MB），用于部分界面的 JPG 回落 |

生成后 `hvcC` 应为 `chroma_format=1`；尺寸与本机 4:2:0 版本一致即可，不绑定具体字节数。

```bash
# 1) 建 APFS 卷并放入素材（卷名 LoginWP，建议 quota 256MB）
diskutil apfs addVolume disk0 APFS LoginWP -quota 256m
diskutil mount LoginWP
cp loginwp-assets/DefaultAerial.heic loginwp-assets/DefaultAerial.jpg /Volumes/LoginWP/
# 2) 部署 fstab + LaunchDaemon 并只读挂载到系统壁纸目录
sudo bash scripts/install-loginwp.sh
```

- `/etc/fstab` 写 `UUID=<LoginWP卷UUID> none apfs ro,noauto 0 0`，阻止卷自动挂到 `/Volumes`；卷变只读后要写文件需 `mount_apfs -o rw`。
- 守护 `/Library/LaunchDaemons/com.tm2117.loginwp.plist` + `/usr/local/bin/loginwp-mount.sh`（新系统需先 `mkdir -p /usr/local/bin`），开机把卷只读挂载覆盖 `/System/Library/Wallpapers/.default`，日志 `/var/log/loginwp.log`。
- 验收：`grep mounted /var/log/loginwp.log` 出现 `mounted ... -> /System/Library/Wallpapers/.default`，且登录界面肉眼确认无竖/横绿条、无偏蓝。
- 素材需重建时（系统壁纸画面或文件名变化）重跑 `scripts/make-loginwp-assets.sh` 即可，脚本内部完成 HEIC→PNG→HEIC 与 JPG 两步转码，不必手工拼 `sips` 命令。

临时替代：系统设置 → 用户与群组 → 自动登录，冷启动直接进桌面跳过该界面（不解决其他 4:4:4 HEIC 在 CoreImage/Metal 下的显示问题）。完整根因见 [login-greenbar.md](login-greenbar.md)。

### 6.5 安装内置麦克风 HAL 插件（必做，否则没有内置麦）

内核驱动 `TGLDmic.kext` 已随 EFI 注入，但 Core Audio 插件必须单独安装：

```bash
sudo installer -pkg tools/TGLDmic-HAL/TGLDmic-driver-component.pkg -target /
sudo killall coreaudiod
```

然后在 系统设置 → 声音 → 输入 选择 **Internal Microphone (TGLDmic)**。
详见 [internal-mic.md](internal-mic.md)。

### 6.6 启用 F6~F11 / 小爱键热键（可选）

```bash
bash scripts/install-hotkeys.sh
```

前置条件：EFI 已包含 `SSDT-TM2117-HOTKEY.aml`、config 里的 `QV20→XV20` ACPI Patch、VoodooPS2Keyboard `Custom ADB Map`（仓库 EFI 已配置）。脚本编译并安装用户级守护 `com.tm2117.hotkeys`（ad-hoc 签名），映射写在 `keymap.json`：

- 小爱键（keycode 104）→ 打开 Siri
- F6（105）→ 显示器设置（WMI event 1 → `e076=69`）
- F7（79）→ 区域截图保存桌面（WMI event 2 → `e070=4F`）
- F8（64）→ 任务视图 / Mission Control（WMI event 3 → `e072=40`）
- F9（106）→ 系统设置（WMI event 0x1B → `e073=6A`）
- F11（80）→ 全屏截图保存桌面（物理 PrintScreen 扩展码 `E0 37` → `e037=50`）

注意：Fn+F7 是普通 F7（keycode 98），不绑定动作；F12（Insert）无任何键盘/WMI 事件，不可映射；不要使用 keycode 107/113（与 BrightnessKeys 亮度−/+ 冲突）。

按脚本末尾提示到「系统设置 → 隐私与安全性」为二进制授予**输入监控 + 辅助功能**（截图还需**屏幕录制**），重编译后需删除旧条目重新添加。仅修改 `keymap.json` 时无需重新授权，`launchctl kickstart -k gui/$(id -u)/com.tm2117.hotkeys` 即可生效。卸载：`bash scripts/uninstall-hotkeys.sh`。

### 6.7 睡眠设置

本机睡眠唤醒功能已打通，默认配置即可（显示器 10 分钟、系统 15 分钟）。
若睡眠异常，优先检查 ACPI 是否齐全：`SSDT-DEEPIDLE`、`SSDT-PEPFWD`、`SSDT-LIDWAKE`、`SSDT-PLUG-ALT`、`SSDT-TM2117-TPD0-GPIO`，以及 boot-args 中的 `-s0ix*` 系列参数。

> 睡眠**功能**正常不等于省电：macOS 侧真 S0ix 不可达（封装 C2–C10 全 0%、SLP_S0 恒 0），2026-12-26 已定案改用 S4 兜底——装完后执行 `sudo pmset -a hibernatemode 25 standby 1`，合盖 / 菜单睡眠 / 电源键短按 / 空闲自动睡眠四条路径均走 S4，95 min 实测约 0.16%/h；唤醒按电源键、输密码、十几秒恢复。不要引入 `cstates`、`s0ixfn`、`-btleadvoff` 等实验参数，见 [睡眠专题](sleep.md) 与 [排障 #14](troubleshooting.md#14-睡眠耗电异常p0)。

## 7. 验收清单

| 项 | 期望值 |
|---|---|
| 核显加速 | 「关于本机」Intel Iris Xe Graphics **1536 MB**（不是 19 MB）、Metal 2 |
| 内置 ESP | `EFI/BOOT/BOOTx64.efi` 存在，25 kext / 10 SSDT，`ocvalidate` 0 issue，拔 U 盘可启动 |
| CPU | 12 核（CpuTopologyRebuild 2.0.2，`hw.physicalcpu_max=12`） |
| 触控板 / 触摸屏 | 触控板 TPD0 走 GPIO 中断（`gpioIRQ=8 / gpioPin=8`）；触摸屏 TPL1 轮询，均支持手势 |
| Wi-Fi | 802.11ax（ForbiddenItlwm + `itlwm_he=1`），5GHz 可用、无 6GHz |
| 音频 | 扬声器有声、耳机插拔有输出；内置麦出现 `Internal Microphone (TGLDmic)`（装完 6.5） |
| GPU 利用率 | `ioreg -lw0 -r -c IntelAccelerator` 能读到 `Device Utilization %` |
| 登录界面 | 冷启动无绿条（部署 6.4 后） |
| 睡眠 | 合盖/开盖、电源键、键盘、触控板可唤醒 |
| 稳定性 | 静置无自动重启、无 panic |

## 8. 安装后自检命令

```bash
# 内置麦驱动状态：应看到 BootResult = "OK FW_READY"、TGLDmicPhase = 4
ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'

# 核显与 GPU 利用率
system_profiler SPDisplaysDataType | head -20
ioreg -lw0 -r -c IntelAccelerator | grep -oE '"Device Utilization %"=[^,}]*|"gartUsedBytes"=[^,}]*'

# 音频设备
system_profiler SPAudioDataType | head -30

# Wi-Fi / 蓝牙
networksetup -listallhardwareports
```

确认无误后，用 [ocvalidate](https://github.com/acidanthera/OpenCorePkg)（与 OpenCore 同版本）校验修改过的 config.plist。

## 9. 升级 macOS 注意

- 每次系统升级（build 号变化）后，`ForbiddenItlwm` / `BTLEAdvFixup` 需要配套升级，否则 WiFi/蓝牙可能失效。
- `WhateverXe` 版本必须与 `WhateverXe Graphics` 配对（0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6）。
- 若使用 LoginWP 绿条修复，macOS 升级后需复核系统默认壁纸路径/文件名是否变化，必要时重跑 `scripts/make-loginwp-assets.sh` 生成素材并重做镜像（见 [login-greenbar.md](login-greenbar.md)）。
- 升级会覆盖 `WhateverXe Graphics` 装入的系统扩展，升级后重新安装同版本 pkg 并重启。
- 升级前请保留旧 EFI 备份与可启动 U 盘。
