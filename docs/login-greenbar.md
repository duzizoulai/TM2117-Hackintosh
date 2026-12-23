# 冷启动登录界面绿条 / 横条 / 偏蓝：根因与修复

> 更新：2026-12-22 · 适用 macOS Tahoe 26.7.4（25G429）· WhateverXe 0.9.0-s0ix / 0.8.7 均复现
> 状态：**已定位根因并提供可验证的规避修复**（不改驱动、不改系统文件）；上游 issue 已提交：[b00t0x/WhateverXe#374](https://github.com/b00t0x/WhateverXe/issues/374)

## 一、现象

冷启动首次进入 loginwindow（用户选择 / 密码界面）时：

- 屏幕水平正中一条贯穿全高的**绿色竖向条带**（约 214px 宽），内部为绿/深蓝相间的横向条纹；
- 条带以外区域整体**偏蓝/偏暗**，底部叠有若干黄色横条；
- 登录进桌面后立即消失；锁屏/注销再登录不复现；安全模式（无图形加速）不复现。

像素指纹（2880×1800）：

| 特征 | 数值 |
|---|---|
| 绿带 x 范围 | 1333–1546（**214px**，水平居中） |
| 条纹周期 | **53.33px**（亮 27px + 暗 26px） |
| 几何换算 | 4K 源图 3840×2160 → 2880×1800 缩放 5/6：256px×5/6≈213.3px；64 行×5/6≈53.3px |

## 二、根因

登录界面默认壁纸是 `/System/Library/Wallpapers/.default/DefaultAerial.heic`（`DefaultDesktop.heic` 为指向它的符号链接）。该 HEIC 为 **HEVC 4:4:4**（`hvcC`：`profile_idc=4`、`chroma_format=3`、8bit）。

本机（Iris Xe `8086:46A6` + WhateverXe）在 `CoreImage` + `Metal(GPU)` 路径渲染 **4:4:4 双平面 YUV** 时色度采样错误，表现为整屏偏蓝 + 居中 256px 列绿带 + 每 64 行一条横条（缩放后即 214px / 53.33px）。

最小复现（命令行/Playground）：

```swift
let ci = CIImage(contentsOf: URL(fileURLWithPath: "/System/Library/CoreServices/DefaultDesktop.heic"))!
let ctx = CIContext(options: [.useSoftwareRenderer: false])   // GPU/Metal
let cg = ctx.createCGImage(ci, from: ci.extent)               // → 绿带 + 横条 + 偏蓝
```

对照实验结论：

| 路径 | 结果 |
|---|---|
| `CIContext(useSoftwareRenderer: true)` 软件渲染 | 正常 |
| ImageIO 直接解码 / `sips` 转码 | 正常 |
| 合成 `kCVPixelFormatType_444YpCbCr8BiPlanarFullRange` 走 CI GPU | 严重横条（纯色块也变色） |
| 合成 `420f` / `BGRA` / JPEG / PNG 走 CI GPU | 全部正常 |

→ 问题出在 **Metal 路径对 4:4:4 双平面 YUV 的采样/格式处理**，与壁纸内容、分辨率、HiDPI、面板补丁无关。

## 三、修复方案（LoginWP 4:2:0 只读镜像）

不改用户桌面壁纸、不改驱动，只把「登录界面默认壁纸」换成同画面的 **4:2:0 HEVC** 版本，开机时用一个小 APFS 卷只读覆盖系统壁纸目录。

| 组件 | 内容 |
|---|---|
| APFS 卷 | `LoginWP`（建议 quota 256MB），内含 `DefaultAerial.heic`（`scripts/make-loginwp-assets.sh` 一键生成：`sips` 从原图经 HEIC→PNG→HEIC，`hvcC chroma_format=1`，约 786KB）与 `DefaultAerial.jpg` |
| `/etc/fstab` | `UUID=<LoginWP卷UUID> none apfs ro,noauto 0 0`（禁止自动挂到 `/Volumes`） |
| LaunchDaemon | `com.tm2117.loginwp` → `/usr/local/bin/loginwp-mount.sh`（`RunAtLoad`） |
| 挂载动作 | 先卸 `/Volumes/LoginWP`，再 `mount_apfs -o ro /dev/diskXsY /System/Library/Wallpapers/.default` |

仓库 `scripts/` 提供完整脚本：

```bash
sudo bash scripts/install-loginwp.sh     # 首次安装（需先建好 LoginWP 卷，并用 make-loginwp-assets.sh 生成的 4:2:0 文件放入卷内）
sudo bash scripts/fix-loginwp.sh         # 卷被自动挂到 /Volumes 导致"假成功"时修复
sudo bash scripts/uninstall-loginwp.sh   # 完整回滚（卸载卷、清 fstab、删守护进程）
```

脚本内的卷 UUID / 设备名是实测机器示例值，换机后请按 `diskutil info` 替换。

素材不必手工转码，直接运行下面脚本即可一键完成（内部就是 `sips` 的 HEIC→PNG→HEIC 与 JPG 两步，默认输出 `./loginwp-assets/`，其中 `DefaultAerial.heic` 为 4:2:0）：

```bash
bash scripts/make-loginwp-assets.sh            # 输出到 ./loginwp-assets/
cp loginwp-assets/DefaultAerial.heic loginwp-assets/DefaultAerial.jpg /Volumes/LoginWP/
```

### 验证

- `mount` 显示 `LoginWP 卷 on /System/Library/Wallpapers/.default (apfs, ro)`；
- 目标目录 `DefaultAerial.heic` 大小与 4:2:0 镜像一致；
- 冷启动登录界面无绿带 / 横条 / 偏蓝，画面与原壁纸一致。

## 四、踩过的坑

1. **不要试图往 `/var/db/Wallpapers/<UUID>/Wallpaper.png` 塞图**：开机后该目录被系统保护，连 root 也会被拒（`chmod`/`touch` EPERM），SecurityAgent 最终回退默认 HEIC。
2. **`diskutil mount -mountPoint <目标>` 会假成功**：卷被 DiskArbitration 自动挂到 `/Volumes/LoginWP` 时，命令返回成功但不会改挂载点。必须用 `/etc/fstab` 的 `noauto` + `mount_apfs` 显式指定挂载点。
3. **挂载时机**：必须在 loginwindow 读壁纸前完成；LaunchDaemon `RunAtLoad` 实测开机 +2s 即可。
4. **替换文件必须是真 4:2:0**：用 `sips -s format heic` 从 PNG 转出，确认 `hvcC` 中 `chroma_format=1`；直接运行 `scripts/make-loginwp-assets.sh` 可免去手工拼命令行。

## 五、边界与临时替代

- 镜像仅覆盖 `/System/Library/Wallpapers/.default`（只读，两张图），不修改任何系统文件、不动 EFI/kext；
- **macOS 升级后需复核**：若默认壁纸路径/文件名变化，需重做镜像；
- 临时替代：开启自动登录直接进桌面也可绕过该界面，但不解决其他 4:4:4 HEIC 经 CoreImage/Metal 预览时的显示问题；
- 上游 issue 要点：`hvcC`（profile_idc=4 / chroma_format=3）、CI GPU vs SW 对比、444f 最小复现、420f/BGRA 对照、几何换算（256px→214px、64→53.33px）。
