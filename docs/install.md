# 全新安装指南

> 适用：Xiaomi Book Pro 14 2022（TM2117）/ i5-1240P / 16G / 三星 OLED 内屏
> 目标系统：macOS Tahoe 26.7.4（25G424 / 25G429）· OpenCore 1.0.8 · SMBIOS `MacBookPro16,1`

## 0. 准备

- 一台 Mac（任意可运行最新系统的 Mac）用于制作安装 U 盘。
- 一个 ≥ 32 GB U 盘（数据会被清空）。
- **先备份原系统**（本机现为 macOS 单系统，重装会清空硬盘）。
- 重要：**保留一个能启动的备用 U 盘**，改 EFI 后若引导失败可用它回退。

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
```

## 4. BIOS 设置（开机按 F2）

- 关闭 **Secure Boot**（本机 BIOS 里唯一需要改的项）
- 本机 BIOS **没有** VT-d、Fast Boot、SATA/存储模式（AHCI）的对应设置项，无法调整：VT-d 由 config 里的 `DisableIoMapper` 兜底，本机为 NVMe 存储，不涉及 SATA 模式
- 启动顺序把 U 盘放第一，或开机按 **F12** 选 U 盘
- BIOS 启动项列表中如有残留的 Windows Boot Manager 可删除（本机现为 macOS 单系统）

## 5. 安装 macOS

1. U 盘启动进入 OpenCore 菜单，选择 Install macOS Tahoe。
2. 进入磁盘工具，把目标分区抹为 **APFS（GUID 分区图）**（本机为 macOS 单系统，整盘抹掉即可）。
3. 安装过程会自动重启 2~3 次，**每次都从 U 盘 OpenCore 引导**，选择磁盘上的安装项继续。

## 6. 安装后配置

### 6.1 把 EFI 落到硬盘（否则拔 U 盘无法启动）

```bash
diskutil mount disk0s1          # 挂载硬盘 ESP（编号按实际）
rm -rf /Volumes/EFI/EFI
cp -R /path/to/repo/EFI /Volumes/EFI/
find /Volumes/EFI/EFI -name "._*" -delete
```

### 6.2 安装 WhateverXe Graphics 0.4.6（必做，核显加速依赖）

`WhateverXe.kext` 只是内核侧插件，核显要拿到 Metal 加速还需要系统侧安装配套的 **WhateverXe Graphics 0.4.6**（约 95 MB，本仓库不分发）：

```bash
# 从上游下载：https://github.com/b00t0x/WhateverXe-Graphics/releases （v0.4.6）
sudo installer -pkg WhateverXe-Graphics-0.4.6.pkg -target /
```

版本必须与 `WhateverXe` 配对（0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6）。安装后重启，用 `system_profiler SPDisplaysDataType` 确认「芯片组型号」为 Intel Iris Xe、显存为动态 1536 MB。

### 6.3 安装内置麦克风 HAL 插件（必做，否则没有内置麦）

内核驱动 `TGLDmic.kext` 已随 EFI 注入，但 Core Audio 插件必须单独安装：

```bash
sudo installer -pkg tools/TGLDmic-HAL/TGLDmic-driver-component.pkg -target /
sudo killall coreaudiod
```

然后在 系统设置 → 声音 → 输入 选择 **Internal Microphone (TGLDmic)**。
详见 [internal-mic.md](internal-mic.md)。

### 6.4 修复首次登录界面绿条（可选，推荐）

绿条根因是系统默认壁纸 HEVC 4:4:4 在本机 Metal/CoreImage 下的色度采样错误。完整方案见 [login-greenbar.md](login-greenbar.md)：建一个 APFS 卷 `LoginWP` 放同画面 4:2:0 HEIC/JPEG，用 `/etc/fstab` + LaunchDaemon 开机只读挂载到 `/System/Library/Wallpapers/.default`；仓库 `scripts/install-loginwp.sh` / `fix-loginwp.sh` / `uninstall-loginwp.sh` 提供安装/修复/回滚。

临时替代：系统设置 → 用户与群组 → 自动登录，冷启动直接进桌面跳过该界面（不解决其他 4:4:4 HEIC 在 CoreImage/Metal 下的显示问题）。

### 6.5 启用 F6~F11 / 小爱键热键（可选）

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

### 6.6 睡眠设置

本机睡眠已打通，默认配置即可（显示器 10 分钟、系统 15 分钟）。
若睡眠异常，优先检查 ACPI 是否齐全：`SSDT-DEEPIDLE`、`SSDT-PEPFWD`、`SSDT-LIDWAKE`、`SSDT-PLUG-ALT`、`SSDT-TM2117-TPD0-GPIO`，以及 boot-args 中的 `-s0ix*` 系列参数。

## 7. 安装后自检

```bash
# 内置麦驱动状态：应看到 BootResult = "OK FW_READY"、TGLDmicPhase = 4
ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'

# 核显
system_profiler SPDisplaysDataType | head -20

# 音频设备
system_profiler SPAudioDataType | head -30

# Wi-Fi / 蓝牙
networksetup -listallhardwareports
```

确认无误后，用 [ocvalidate](https://github.com/acidanthera/OpenCorePkg)（与 OpenCore 同版本）校验修改过的 config.plist。

## 8. 升级 macOS 注意

- 每次系统升级（build 号变化）后，`ForbiddenItlwm` / `BTLEAdvFixup` 需要配套升级，否则 WiFi/蓝牙可能失效。
- `WhateverXe` 版本必须与 `WhateverXe Graphics` 配对（0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6）。
- 若使用 LoginWP 绿条修复，macOS 升级后需复核系统默认壁纸路径/文件名是否变化，必要时重做 4:2:0 镜像（见 [login-greenbar.md](login-greenbar.md)）。
- 升级前请保留旧 EFI 备份与可启动 U 盘。
