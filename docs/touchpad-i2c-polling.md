# 触控板方案（GXT7863）：GPIO 中断 + VoodooI2CHID 补丁

> 触控板：Goodix GXT7863（`\_SB.PC00.I2C0.TPD0`，HID `PNP0C50`，I2C 地址 0x2C）
> 触摸屏：Goodix GXTP7936（`\_SB.PC00.I2C1.TPL1`）
> 驱动版本：VoodooI2C 2.9.1（原版）+ 自编译 VoodooGPIO（含 `VoodooGPIOTigerLakeLP`）+ VoodooI2CHID 2.9.1（2 处二进制补丁）

## 一、问题背景

本机 DSDT 中触控板 `_CRS` 带了一条 **APIC 中断（pin 0x20）**，但这条中断线实际没有接通（"死线"）。原生 VoodooI2C 的流程：

1. `VoodooI2CDeviceNub::getDeviceResources()` 先调 `validateAPICInterrupt()` 判断 APIC 中断是否有效（pin ≤ 0x2F 即判有效）；
2. 一旦判有效，就直接按 APIC 中断模式工作，**永远不会进入轮询分支**；
3. 结果驱动栈建起来了，却收不到任何数据——表现为触控板完全无输入。

触摸屏（TPL1）的 `_CRS` 没有中断资源，天然走轮询，因此驱动栈正常——实测触摸屏可用并支持手势。

## 二、最终方案（当前 EFI 使用的组合）

1. **SSDT-TM2117-TPD0-GPIO.aml**（源码 `ACPI/SSDT-TM2117-TPD0-GPIO.dsl`）：为 TPD0 建立 GPIO 中断映射（GpioInt → Tiger Lake-LP GPIO 控制器，pin 8）。
2. **自编译 VoodooGPIO**：原版 2.9.1 缺少 `VoodooGPIOTigerLakeLP` 类，无法驱动本机 GPIO 控制器；自行补类后放入 `VoodooI2C.kext/Contents/PlugIns/`。
3. **VoodooI2CHID 保留 2 处二进制补丁**（见下）：轮询间隔 2ms→7ms、读失败丢弃脏数据。这两处对 GPIO 中断模式同样有益（防御半帧/脏帧）。
4. `config.plist` 的 `DeviceProperties` 对 I2C 控制器保留 `force-polling` 属性作为兜底。

效果：移动/点击/双指滚动正常，无漂移、无 stall；睡眠唤醒后触控板仍可作为唤醒源。

> 已知竞态：带扩展坞冷启动时偶发 VoodooInput 只绑到触摸屏引擎（TPL1），触控板无反应；拔 dock 重启恢复，正常实例数 `ioreg -lw0 | grep -c '+-o VoodooInput '` = 2。根因指向 VoodooI2C 2.9.1 `NativeEngine::start()` 时序，见 [troubleshooting #16](troubleshooting.md#16-触控板-voodooinput-竞态带-dock-冷启动)。

> 当前 `EFI/OC/Kexts/VoodooI2C.kext` 主二进制为**原版未打补丁**（本机靠 GPIO 中断工作），
> `VoodooI2CHID` 已打补丁 3、4。

## 三、备用方案：强制轮询（历史路线，仍可用）

GPIO 方案未就绪时的做法：不改 ACPI，直接改 VoodooI2C 二进制关掉 APIC 中断判定，让驱动落入轮询分支。

### 补丁 1 — VoodooI2C：禁用 APIC 中断判定

- 符号：`VoodooI2CDeviceNub::validateAPICInterrupt()`（`__ZN18VoodooI2CDeviceNub21validateAPICInterruptEv`）
- 文件偏移：`0x286C`
- 原始字节（8）：`55 48 89 E5 41 57 41 56`
- 补丁字节（6）：`B8 C7 02 00 E0 C3`（`mov eax, 0xE00002C7; ret`，返回 `kIOReturnUnsupported`）

### 补丁 2 — VoodooI2C：禁用中断能力上报

- 符号：`VoodooI2CDeviceNub::getInterruptType(int,int*)`（`__ZN18VoodooI2CDeviceNub16getInterruptTypeEiPi`）
- 文件偏移：`0x2980`
- 原始字节（8）：`55 48 89 E5 80 BF B8 00`
- 补丁字节（6）：`B8 C7 02 00 E0 C3`

作用：`VoodooI2CHIDDevice::handleStart()` 会通过 `getInterruptType()` 询问中断能力；返回"不支持"后 `interruptEventSource` 创建失败 → 走 `simulateInterrupt()` 轮询（与触摸屏同一路径）。

> ⚠️ 补丁 1 与 2 **缺一不可**：只打 1 会驱动栈建立但无输入；只打 2 中断源创建仍成功。
> 该方案还需 boot-args `-vi2c-force-polling`（或 DeviceProperties `force-polling`）。

## 四、VoodooI2CHID 的 2 处补丁（当前 EFI 已应用）

### 补丁 3 — 轮询间隔 2ms → 7ms

- 文件：`VoodooI2CHID.kext/Contents/MacOS/VoodooI2CHID`
- 两处立即数：`0x7950`、`0x7997`（2.9.1 版本偏移）
- `02`（`INTERRUPT_SIMULATOR_TIMEOUT_BUSY` = 2ms）→ `07`（7ms）
- 原因：GXT7863 约每 8ms 更新一次报告，2ms 轮询容易读到"更新到一半"的半帧导致光标漂移；7ms + 原有 `IOSleep(1)` ≈ 8ms，与 ReportInterval（8000µs）对齐。

### 补丁 4 — 读取失败时丢弃脏数据

- 位置：`getInputReport()` 内 `readI2C` 调用之后
- `0x6C18`：保留原 `call readI2C`（`E8` + 重定位，由内核解析到 VoodooI2C.kext）——**不可删除其重定位**。
- `0x6C1D`（7 字节，原 `45 0F B7 26 4D 85 E4`）：改为 `E9 34 BE FF FF 90 90`（`jmp 0x2A56; nop; nop`）。
- `0x2A56` 代码洞桩（22 字节，复用本机不匹配的 `VoodooI2CAccelerometerSensor::handleInterruptReport` 函数体）：

  ```
  85 C0                 test eax, eax          ; 检查 readI2C 返回值
  74 06                 jz   +6                ; 成功(0)则跳过清零
  66 41 C7 06 00 00     mov  word ptr [r14], 0 ; 失败：返回长度清零
  45 0F B7 26           movzwl (%r14), %r12d   ; 原指令：读长度
  4D 85 E4              testq %r12, %r12       ; 原指令：判 0
  E9 B8 41 00 00        jmp  0x6C24            ; 跳回原流程
  ```

- 原因：I2C 读失败时原代码会把未初始化/旧堆数据当成有效触摸报告注入，导致光标"毫无规律瞬移"；补丁在失败时清零长度，丢弃脏数据。

## 五、⚠️ 曾犯过的错误

1. **不要手工删除 `0x6C19` 的外部重定位**：`call readI2C` 依赖内核启动时把地址解析到 VoodooI2C.kext。早期方案误删重定位并用代码洞里的 `call 0x29ce` 代替，但那是 VoodooI2C.kext 里 `readI2C` 的地址，不是 VoodooI2CHID 的 → 第一次轮询即崩溃，**Apple logo 后无限重启**。正确做法：保留 `0x6C18` 的 `call` 与重定位，只在 `0x6C1D` 之后插入纯本地判断桩。
2. 代码洞桩内**不能有任何 `call`**，只能 `test/mov/jmp`，否则又要处理重定位。
3. 补丁 1/2 的 6 字节补丁会覆盖函数开头 6 字节；因为直接 `ret`，后续原指令不再执行，无需补齐。
4. 用 SSDT 直接改 `_CRS` 的方案在本机 DSDT 上行不通：OpenCore 的 `Base` 路径未命中，SSDT 重复定义 `_CRS` 被拒（`AE_ALREADY_EXISTS`），已废弃（TPD0-GPIO 方案是新增 GpioInt 资源，不是覆盖 `_CRS`）。

## 六、升级驱动后如何重打补丁

二进制升级会重排，**偏移会变**：

1. `nm -m <二进制>` 找目标符号地址；
2. `otool -l` 读 `__TEXT,__text` 的 `vmaddr` 与 `fileoff`，换算 `文件偏移 = 符号地址 - vmaddr + fileoff`；
3. 补丁 3/4 需 `otool -tV` 反汇编定位 `INTERRUPT_SIMULATOR_TIMEOUT_BUSY` 立即数与 `getInputReport` 中 `call readI2C` 之后的指令流，并找一块不用的函数体做代码洞。

## 七、自编译 VoodooGPIO

原版 VoodooGPIO 的命中的 GPIO 控制器类里没有 Tiger Lake-LP。自编译时新增 `VoodooGPIOTigerLakeLP` 类（IOPCIDevice 匹配 + 中断处理），产物放入 `VoodooI2C.kext/Contents/PlugIns/VoodooGPIO.kext`。

注意：独立编译 kext 必须自带 `KMOD_EXPLICIT_DECL` 入口并做 ad-hoc 签名（`codesign -s - --force`），否则加载失败。
