# 安装期配置（EFI-install）

本目录只放一份 `config.plist`，它是 `EFI/OC/config.plist`（日常版）的**安装期版本**。驱动、ACPI、Drivers、Tools 全部沿用 `EFI/` 里的那一套，不重复存放二进制。

## 与日常版的差异（只有这 6 处）

| # | 位置 | 日常版 | 安装期 | 作用 |
|---|---|---|---|---|
| 1 | `NVRAM/Add/7C436110-…/boot-args` | 15 项 | 末尾追加 ` -v keepsyms=1 debug=0x100` | `-v` 看卡在哪一步；`keepsyms=1` 让 panic 栈带函数名；`debug=0x100` panic 停屏不自动重启，便于拍照 |
| 2 | `Misc/Boot/ShowPicker` | `false` | `true` | 显示 OpenCore 菜单，手动选安装项 / `macOS Installer` / 系统盘 |
| 3 | `Misc/Boot/Timeout` | `0` | `10` | 菜单停留 10 秒 |
| 4 | `Misc/Boot/HideAuxiliary` | `true` | `false` | 连 Recovery 等辅助项一起显示 |
| 5 | `Misc/Debug/SysReport` | `true` | `false` | 安装期不再每次开机向 ESP 写报告 |
| 6 | `Kernel/Quirks/PanicNoKextDump` | `true` | `false` | panic 时把已加载 kext 列表打到屏幕 |

其余键值（含 `csr-active-config`、`SecureBootModel`、`ScanPolicy`、全部 kext/ACPI 条目）与日常版逐字节一致。

## 用法

1. 制作安装 U 盘时，先把 `EFI/` 整个复制到 U 盘 EFI 分区根目录（`<U盘ESP>/EFI/`）。
2. 用本目录的 `config.plist` 覆盖 `<U盘ESP>/EFI/OC/config.plist`，即得到安装期 EFI。
3. 正常安装；首次进桌面后按 [docs/install.md](../docs/install.md) 补装 WhateverXe Graphics 0.4.6 与 LoginWP。
4. 系统稳定后换回 `EFI/OC/config.plist`（去掉 `-v` 滚屏与 panic 停屏）。

## 三码

两份 config 的 `MLB` / `SystemSerialNumber` / `SystemUUID` / `ROM` 都是**空值**。安装前用 GenSMBIOS 按 `MacBookPro16,1` 生成后填入 `PlatformInfo → Generic`，留空只能得到不可用于 iCloud/iMessage 的临时身份。
