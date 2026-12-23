# ACPI 源码（SSDT）

本目录存放自制的 SSDT 源码（`.dsl`）。EFI 里实际使用的是编译后的 `.aml`（位于 `EFI/OC/ACPI/`）。

| 文件 | 作用 |
|---|---|
| `SSDT-EC-TM2117.dsl` | 伪装 EC + USBX（USB 电源属性），由 Acidanthera SSDT-EC-USBX 改编，适配 `PC00.LPCB` |
| `SSDT-TM2117-PNLF.dsl` | 内屏背光设备 PNLF（OLED 亮度控制） |
| `SSDT-TM2117-TPL1.dsl` | 触摸屏 `_CRS` 轮询资源（Darwin 专用） |
| `SSDT-TM2117-TPD0-GPIO.dsl` | 触控板 `_CRS` 新增 GpioInt 中断映射（Tiger Lake-LP GPIO，pin 8 / `0x00C8`） |
| `SSDT-LIDWAKE.dsl` | 盖子 `LID0` `_PRW` → EC GPE `0x6e` 唤醒源（S0ix 睡眠链路） |
| `SSDT-TM2117-HOTKEY.dsl` | WMID `QV20` 重定义（配合 config 的 `QV20→XV20` ACPI Patch）：F6/F7/F8/F9 WMI 事件转 PS2 扩展扫描码，供 VoodooPS2 `Custom ADB Map` 与 `com.tm2117.hotkeys` 使用 |

## 编译

```bash
iasl -p SSDT-EC-TM2117.aml SSDT-EC-TM2117.dsl
iasl -p SSDT-TM2117-PNLF.aml SSDT-TM2117-PNLF.dsl
iasl -p SSDT-TM2117-TPL1.aml SSDT-TM2117-TPL1.dsl
iasl -p SSDT-TM2117-TPD0-GPIO.aml SSDT-TM2117-TPD0-GPIO.dsl
iasl -p SSDT-LIDWAKE.aml SSDT-LIDWAKE.dsl
iasl -p SSDT-TM2117-HOTKEY.aml SSDT-TM2117-HOTKEY.dsl
```

把生成的 `.aml` 放进 `EFI/OC/ACPI/`，并在 `config.plist → ACPI → Add` 中启用。

## 仅提供二进制（aml）的 SSDT

以下 SSDT 在 EFI 中只以 `.aml` 形式提供（由外部脚本/样例生成，源码未随仓库分发）：

- `SSDT-DEEPIDLE.aml`、`SSDT-PEPFWD.aml`：S0ix 睡眠/唤醒链路（S0ixStandby 配套）
- `SSDT-PLUG-ALT.aml`：CPU 电源管理（OpenCore 官方样例二进制）

如需修改，可用 `iasl -d` 反编译 `.aml` 得到 `.dsl` 后编辑。
