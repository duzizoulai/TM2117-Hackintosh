# 全盘重装 macOS（TM2117）操作文档

> 机型：Xiaomi Book Pro 14 2022（TM2117）/ i5-1240P / 16G / KIOXIA 512G 单盘
> 目标：macOS Tahoe 26.7.4（25G424 / 25G429）· APFS · GUID 分区图 · OpenCore 1.0.8 · SMBIOS `MacBookPro16,1`
> 场景：整盘抹掉、只装 macOS 单系统（旧系统、旧 ESP、旧恢复分区全部清零）
> 与 [install.md](install.md) 的关系：install.md 是入门流程，本文是从零到验收的逐步清单，可独立照做。

## 一、准备

| 项 | 说明 |
|---|---|
| macOS 安装器 | Apple 官方 `Install macOS Tahoe.app`：`softwareupdate --fetch-full-installer --full-installer-version 26.7.4`，或 App Store 下载；Windows 环境需准备可引导的 DMG/ISO（安装器 `.pkg` 不能刻录成启动盘） |
| U 盘 | ≥ 32 GB，制作过程会清空；**装完后保留作急救/重装盘，不要格式化** |
| EFI | 本仓库 `EFI/`，使用前先把三码填成你自己的（见第三节） |
| 核显加速 pkg | **WhateverXe Graphics 0.4.6**（上游 Releases 下载，约 95 MB；本仓库不分发） |
| 可选组件 | `tools/TGLDmic-HAL/TGLDmic-driver-component.pkg`（内置麦）、`scripts/make-loginwp-assets.sh`（生成登录界面壁纸素材）、`scripts/install-hotkeys.sh`（热键） |
| 写盘工具 | macOS 侧 `createinstallmedia`；Windows 侧 balenaEtcher + `diskpart`（或 DiskGenius） |
| 备份 | 旧盘上有用的数据先拷走；重装后旧系统、旧 LoginWP 卷、旧 ESP 均不可恢复 |

## 二、制作安装 U 盘

### 2.1 macOS 环境

```bash
# 1) 写入安装镜像（MyVolume 换成你的 U 盘卷名）
sudo /Applications/Install\ macOS\ Tahoe.app/Contents/Resources/createinstallmedia \
     --volume /Volumes/MyVolume --nointeraction

# 2) 挂载 U 盘 EFI 分区并放入本仓库 EFI
diskutil list                     # 认出 U 盘的 diskX
diskutil mount diskXs1
rm -rf /Volumes/EFI/EFI           # 镜像自带的 EFI 先删
cp -R /path/to/repo/EFI /Volumes/EFI/
find /Volumes/EFI/EFI -name "._*" -delete

# 3) 覆盖为安装期配置
cp /path/to/repo/EFI-install/config.plist /Volumes/EFI/EFI/OC/config.plist
find /Volumes/EFI/EFI -name "._*" -delete
```

> 安装期配置（`EFI-install/config.plist`）与日常版 `EFI/OC/config.plist` 只有 6 处差异：boot-args 末尾追加 ` -v keepsyms=1 debug=0x100`、`ShowPicker=true`、`Timeout=10`、`HideAuxiliary=false`、`SysReport=false`、`PanicNoKextDump=false`。前四项让开机可见菜单与滚屏日志、panic 时停屏；后两项避免安装期反复往 ESP 写报告。完整对照见 [EFI-install/README.md](../EFI-install/README.md)。Windows 侧同样操作：把 `config.plist` 覆盖到 U 盘 ESP 的 `EFI\OC\config.plist`。系统稳定后换回日常版 `EFI/OC/config.plist`（去掉 `-v` 滚屏与 panic 停屏）。

### 2.2 Windows 环境

1. balenaEtcher：`Flash from file` 选可引导 DMG → `Select target` 选 U 盘（核对容量）→ `Flash!`，等待校验完成。
2. 管理员 PowerShell 挂载 U 盘 ESP：

```
diskpart
list disk                       （按容量认出 U 盘编号）
select disk <N>
list partition                  （选类型为系统的 FAT32 小分区，通常 Partition 1）
select partition 1
assign letter=Z
exit
```

3. 删旧 EFI、拷新 EFI：

```powershell
if (Test-Path Z:\EFI) { Remove-Item -Recurse -Force Z:\EFI }
robocopy "E:\path\to\repo\EFI" "Z:\EFI" /E /NFL /NDL /NJH /NJS /NP
# robocopy 退出码 0~7 为成功，>=8 才是失败
$LASTEXITCODE
```

4. 校验（不通过就不要继续）：

```powershell
Test-Path Z:\EFI\BOOT\BOOTx64.efi                       # True
Test-Path Z:\EFI\OC\OpenCore.efi                        # True
(Get-ChildItem Z:\EFI\OC\Kexts -Directory).Count        # 25
(Get-ChildItem Z:\EFI\OC\ACPI -Filter *.aml).Count      # 10
```

> 常见错误是拷成 `Z:\EFI\EFI\BOOT\...`（套娃），开机表现为选 U 盘后黑屏或直接回 BIOS。确认 `Z:\EFI` 下直接是 `BOOT`、`OC` 两个子目录。U 盘 ESP 挂不出来时，用 DiskGenius 检查是否缺少 FAT32 的 ESP 分区，必要时新建 ≥ 200 MB 的 EFI System Partition。

## 三、填入你自己的 SMBIOS 三码

本仓库 `EFI/OC/config.plist` 的 `PlatformInfo → Generic` 中 `MLB` / `SystemSerialNumber` / `SystemUUID` / `ROM` 已清空（`EFI-install/config.plist` 同样为空值，两份各填一次）。用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 按 `MacBookPro16,1` 生成后填入；`ROM` 填本机网卡 MAC 或随机 6 字节。

- 三码属于个人凭据：不要提交、不要截图外发、不要写进日志。
- 三码变化后若 iCloud / iMessage 异常，回 OpenCore 菜单执行一次 Reset NVRAM。
- 三码留空时可以完成安装，但无法用于 iCloud / iMessage / App Store 购买。

## 四、BIOS

1. 关机插好 U 盘（优先机身 USB-A 口，不要用扩展坞）。
2. 开机按 **F2** 进 BIOS（部分批次 `Fn+F2`；进不去就按 F12 → 启动菜单 → Setup）。
3. `Security` → 设置管理员/超级密码（两次输入，记住它，改 Secure Boot 需要）。
4. `Security` → `Secure Boot` → **Disabled**（灰色不可选时先 F10 保存退出一次再进）。
5. F10 保存退出；开机按 **F12**，选带 `UEFI:` 前缀的 U 盘项。

本机 BIOS 可调项很少：VT-d、Fast Boot、SATA/存储模式均无对应设置项，保持默认即可，config 已做兜底（`DisableIoMapper` 等）。

## 五、安装 macOS

1. OpenCore 菜单（安装版 config 有 10 秒倒计时）里选 U 盘上的安装项，不要选内置盘上的旧项。
2. 进入安装器 → 实用工具 → 磁盘工具 → 菜单栏「显示 → 显示所有设备」。
3. 选中**最顶层内置物理盘**（带品牌与 512 GB 容量那一行）→ 抹掉：名称 `Macintosh HD`、格式 **APFS**、分区图 **GUID**。
4. 关闭磁盘工具 → 安装 macOS → 选择 `Macintosh HD` → 同意许可，等待 20–40 分钟。
5. 每次自动重启都从 U 盘 OpenCore 引导，并按下表选择：

   | 重启时机 | 选择 |
   |---|---|
   | 第 1 次自动重启后 | 内置盘上的 `macOS Installer` |
   | 第 2 次自动重启后 | 仍选 `macOS Installer`（没有则选 `Macintosh HD`） |
   | 再次重启 | `Macintosh HD`（进入设置助理） |

6. 设置助理：简体中文 → 地区 → 不传输信息 → 暂不登录 Apple ID（稳定 1–2 天后再登）→ 不启用 Siri/定位/分析 → 创建**英文名**账户 → 进桌面（不要开 FileVault）。

## 六、首次进桌面 checklist

按顺序执行，每步都有验收判据。

### 6.1 静置 15 分钟

不做任何操作，确认系统不会在 30–60 秒内自动重启、不出现 panic 屏。安装版 config 带 `-v keepsyms=1 debug=0x100`：真 panic 时会停在屏幕不重启，拍照留 `Kernel Extensions in backtrace` 段后长按电源关机。

### 6.2 安装 WhateverXe Graphics 0.4.6（核显加速，必做）

只放 EFI 不装 pkg 时「关于本机」显示 **19 MB**、无 Metal、桌面全程卡顿——原因是 `/Library/Extensions` 下的 `AppleIntelTGLCompat` + `AppleIntelTGLGraphics / Framebuffer` 与 AuxKC 全盘抹掉后为空。

```bash
sudo installer -pkg ~/Downloads/WhateverXe-Graphics-0.4.6.pkg -target /
sudo reboot
```

重启后验收：

```bash
system_profiler SPDisplaysDataType | grep -E "Chipset|Chipset Model|Metal|VRAM"
```

应显示 1536 MB 动态显存 + Metal 2。版本必须与 EFI 内 `WhateverXe` 配对（0.8.7 / 0.9.0 / 0.9.0-s0ix ↔ Graphics 0.4.6）；除该 pkg 外不要再装其它 WEX 组件。

### 6.3 提权方式

```bash
# 可用 sudo 时直接 sudo；受限环境用系统授权框（不要在脚本/日志里写密码）
osascript -e 'do shell script "<命令>" with administrator privileges'
```

`installer` 用绝对路径 `/usr/sbin/installer`；从网络盘或外置盘直接安装易失败，先拷到 `/tmp`。

### 6.4 把 EFI 写入内置硬盘 ESP

内置盘 EFI 分区一般是 `disk0s1`（FAT32，约 200 MB）。两个 ESP 的挂载点都叫 `/Volumes/EFI`，不能同时挂载。

```bash
diskutil list                                         # 核对内置盘 EFI 分区
mkdir -p ~/efi-backups
sudo dd if=/dev/disk0s1 of=~/efi-backups/esp-before.img bs=1m   # 整分区备份

# 1) 先把 U 盘的 EFI 暂存到桌面，卸载 U 盘 ESP
diskutil mount diskXs1
cp -R /Volumes/EFI/EFI ~/Desktop/EFI-from-usb
diskutil unmount /Volumes/EFI

# 2) 挂内置 ESP，删旧拷新
diskutil mount disk0s1
sudo rm -rf /Volumes/EFI/EFI
sudo cp -R ~/Desktop/EFI-from-usb /Volumes/EFI/EFI
find /Volumes/EFI/EFI -name "._*" -delete

# 3) 校验
ls /Volumes/EFI/EFI/BOOT/BOOTx64.efi /Volumes/EFI/EFI/OC/config.plist
ls /Volumes/EFI/EFI/OC/Kexts | wc -l                  # 25
ls /Volumes/EFI/EFI/OC/ACPI/*.aml | wc -l             # 10
diff -r ~/Desktop/EFI-from-usb /Volumes/EFI/EFI       # 无输出即逐字节一致
xattr -d com.apple.quarantine /Volumes/EFI/EFI/OC/config.plist 2>/dev/null
ocvalidate /Volumes/EFI/EFI/OC/config.plist           # 0 issue
diskutil unmount /Volumes/EFI
```

验收：关机、拔 U 盘、开机按 F12 选内置盘的 UEFI 项，能进 OpenCore 并启动 `Macintosh HD`。**U 盘 EFI 全程不改动**，留作兜底。

### 6.5 重建登录界面壁纸镜像（LoginWP）

系统默认壁纸 `DefaultAerial.heic` 是 HEVC 4:4:4，本机 Metal 路径渲染该格式时出现竖/横绿条与偏蓝。先用脚本从系统壁纸生成同画面的 4:2:0 素材，再替换到 LoginWP 卷：

```bash
# 1) 生成 4:2:0 素材（默认输出到 ./loginwp-assets/）
bash scripts/make-loginwp-assets.sh

# 2) 建 APFS 卷并放素材
diskutil apfs addVolume disk0 APFS LoginWP -quota 256m
diskutil mount LoginWP                             # 挂载点 /Volumes/LoginWP
cp loginwp-assets/DefaultAerial.heic loginwp-assets/DefaultAerial.jpg /Volumes/LoginWP/
diskutil unmount /Volumes/LoginWP

# 3) 写 fstab + 装 LaunchDaemon（脚本从 diskutil info 读卷 UUID 与设备号）
sudo mkdir -p /usr/local/bin
sudo bash scripts/install-loginwp.sh
```

- 脚本会往 `/etc/fstab` 写 `UUID=<LoginWP卷UUID> none apfs ro,noauto 0 0`，防止卷自动挂到 `/Volumes`，并安装 `com.tm2117.loginwp` LaunchDaemon 在开机时把卷只读挂载覆盖 `/System/Library/Wallpapers/.default`。
- fstab 生效后卷只读，需要再往里写文件时先 `sudo mount_apfs -o rw /dev/diskXsY /Volumes/LoginWP`。
- 验收：`grep mounted /var/log/loginwp.log` 出现 `mounted ... -> /System/Library/Wallpapers/.default`；注销到登录界面肉眼确认无绿条、无偏蓝（`diskutil unmount` 后重新登录也可快速复核）。
- 素材需要重建时（例如系统壁纸画面变化）重跑 `scripts/make-loginwp-assets.sh` 再覆盖卷内文件，确认生成物为 4:2:0（`hvcC chroma_format=1`）即可。
- 卸载：`sudo bash scripts/uninstall-loginwp.sh`。

### 6.6 内置麦克风 HAL 插件

```bash
sudo installer -pkg tools/TGLDmic-HAL/TGLDmic-driver-component.pkg -target /
sudo killall coreaudiod
```

验收：系统设置 → 声音 → 输入 出现 `Internal Microphone (TGLDmic)`；`ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'` 显示 `OK FW_READY` / `4`。

### 6.7 热键与后台服务（可选）

```bash
xcode-select --install                 # 需要 swiftc，装命令行工具即可
bash scripts/install-hotkeys.sh
```

到系统设置 → 隐私与安全性，为守护二进制授予**输入监控 + 辅助功能**（截图还需**屏幕录制**）。验收判据：F6/F7/F8/F9/F11 与小爱键均可触发，键盘背光 Fn 可调。

### 6.8 系统设置

- 关闭软件自动更新（通用 → 软件更新 → 自动更新全关），确认稳定后再考虑升级。
- 不要引入任何睡眠实验配置（`cstates`、最小 kext 集合、S0ixSleep、`hibernatemode 25` 等）：macOS 侧 S0ix 不可达，待机 14–17%/h 是平台侧限制，日常插电可睡、拔电不用就关机。
- Apple ID / iCloud 建议稳定 1–2 天后再登录。

## 七、验收清单

| 项 | 判据 |
|---|---|
| 核显 | 「关于本机」Intel Iris Xe Graphics **1536 MB**，`system_profiler` 显示 Metal 2 |
| GPU 利用率 | `ioreg -lw0 -r -c IntelAccelerator` 能读到 `Device Utilization %`（EFI 内 WEX 须为 `6d4e31d5`） |
| CPU | 12 核（`sysctl hw.physicalcpu_max` = 12，CpuTopologyRebuild 2.0.2） |
| ESP | 内置 ESP 引导成功，25 kext / 10 SSDT / `ocvalidate` 0 issue / 无 `._*` 残留 |
| 触控板 / 触摸屏 | TPD0 GPIO 中断、TPL1 轮询；`ioreg -lw0 \| grep -c '+-o VoodooInput '` = 2；手势可用 |
| Wi-Fi / 蓝牙 | 802.11ax（`itlwm_he=1`），AirDrop 可用；无 6GHz 属预期 |
| 音频 | 扬声器有声、耳机插拔有声、内置麦可选 `Internal Microphone (TGLDmic)` |
| 电池 | 电量与充放电正常；循环计数显示 65535 属读取逻辑问题，见 [patched-kexts.md](patched-kexts.md) |
| 登录界面 | 冷启动无竖/横绿条、无偏蓝 |
| 休眠唤醒 | 合盖/开盖、电源键、键盘、触控板均可唤醒 |
| 稳定性 | 静置 15 分钟无自动重启、无 panic；`/Library/Logs/DiagnosticReports` 无新 panic 文件 |

## 八、常见问题

| 现象 | 处理 |
|---|---|
| F12 列表里没有 U 盘 | 换 USB-A 口、重新插拔；确认 U 盘 ESP 内有 `EFI/BOOT/BOOTx64.efi` 且带 `UEFI:` 前缀 |
| 选 U 盘后黑屏 / 回 BIOS | 多为 `EFI/EFI` 套娃或 Secure Boot 未关 |
| 安装器看不到内置盘 | 磁盘工具「显示 → 显示所有设备」；不行重启重进 |
| 进桌面显卡只有 19 MB | 未装 WhateverXe Graphics 0.4.6，按 6.2 补装并重启 |
| 换完 WEX 后 GPU 利用率仍 0 | 确认启动源是内置 ESP（U 盘内可能是旧二进制），`kmutil showloaded` 核对版本 |
| `ocvalidate` 报 quarantine | `xattr -d com.apple.quarantine <config.plist>` |
| EFI 里出现 `._config.plist` 等文件 | `find /Volumes/EFI/EFI -name "._*" -delete`；覆盖 config 后会再生成一个，需再清一次 |
| ESP 挂载失败或挂到错误卷 | 两个 ESP 都叫 `/Volumes/EFI`，先卸载再挂另一个；`diskutil list` 核对设备号 |
| 安装登录壁纸守护时报 `/usr/local/bin` 不存在 | 新系统需先 `sudo mkdir -p /usr/local/bin` |
| LoginWP 卷写不进文件 | fstab `ro,noauto` 已生效，先 `sudo mount_apfs -o rw /dev/diskXsY /Volumes/LoginWP` |
| 登录界面仍有绿条 | 确认卷已只读挂载到 `/System/Library/Wallpapers/.default`（看 `/var/log/loginwp.log`），必要时重跑 `scripts/make-loginwp-assets.sh` 重新生成 4:2:0 素材 |

## 九、回滚与兜底

- **U 盘 EFI 原样保留**：内置 ESP 写坏时仍可用 U 盘引导进系统修复。
- **ESP 整分区备份**：写入前 `dd if=/dev/disk0s1 of=~/efi-backups/esp-before.img bs=1m`，需要时反向写回。
- **单个二进制回滚**：替换 WhateverXe 前先备份整个 `.kext`，出问题换回旧二进制即可（旧版无 GPU 利用率上报，其余功能一致）。
- **LoginWP 可完整撤销**：`sudo bash scripts/uninstall-loginwp.sh` 会卸载卷、清 `/etc/fstab`、删除守护进程。
