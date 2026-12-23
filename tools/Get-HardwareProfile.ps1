<#
.SYNOPSIS
    黑苹果硬件信息采集脚本 —— 面向 Xiaomi Book Pro 14 2022 (TM2117 / i5-1240P)
.DESCRIPTION
    在 Windows 本机运行，导出一份结构化 JSON + 人类可读 TXT，供后续定制 OpenCore EFI。
    采集重点：CPU 拓扑、显卡/声卡/网卡/触控的 PCI 设备路径与 Device ID、
    显示器 EDID(面板型号/链路速率)、ACPI 表、电池、NVMe、USB 控制器。
    零第三方依赖，仅用系统自带 CIM/WMI + 注册表。
.PARAMETER OutputDir
    输出目录。默认写到脚本所在项目根目录下的 03_交付物/hardware-profile/。
    两个文件：<机器名>_<时间戳>.json 和 .txt。
.EXAMPLE
    powershell.exe -ExecutionPolicy Bypass -File .\Get-HardwareProfile.ps1
#>
[CmdletBinding()]
param(
    [string]$OutputDir = ''
)

# ---------- 编码与基础设置 ----------
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

# ---------- 小工具函数 ----------
function Get-CimSafe {
    <# 安全调用 CIM：查询失败时不中断整体采集，返回空数组 #>
    param([string]$Class, [string]$Namespace = 'root\cimv2', [string]$Filter = '')
    try {
        $splat = @{ ClassName = $Class; Namespace = $Namespace; ErrorAction = 'Stop' }
        if ($Filter) { $splat['Filter'] = $Filter }
        $res = @(Get-CimInstance @splat)
        return $res
    } catch {
        Write-Warning ("CIM 查询失败 [{0}]: {1}" -f $Class, $_.Exception.Message)
        return @()
    }
}

function ConvertTo-Hashtable {
    <# 把 CIM 对象展开成有序字典，过滤掉 WMI 元数据字段，值统一转成可序列化类型 #>
    param([Parameter(ValueFromPipeline = $true)]$InputObject)
    process {
        if ($null -eq $InputObject) { return $null }
        $ht = [ordered]@{}
        $InputObject.PSObject.Properties | Where-Object {
            $_.Name -notmatch '^(PS|Cim|__)' -and $null -ne $_.Value
        } | ForEach-Object {
            $v = $_.Value
            if ($v -is [System.Array]) { $v = @($v | ForEach-Object { [string]$_ }) }
            elseif ($v -is [datetime]) { $v = $v.ToString('o') }
            elseif ($v -is [timespan]) { $v = $v.ToString() }
            elseif ($v -isnot [ValueType] -and $v -isnot [string]) { $v = [string]$v }
            $ht[$_.Name] = $v
        }
        return $ht
    }
}

function Get-HardwareIdParts {
    <# 从 PNPDeviceID 里拆出 VEN/DEV/SUBSYS/REV 四个关键 ID —— 黑苹果驱动匹配全靠它 #>
    param([string]$PnpId)
    $out = [ordered]@{}
    if (-not $PnpId) { return $out }
    $ven   = [regex]::Match($PnpId, 'VEN_([0-9A-Fa-f]{4})')
    $dev   = [regex]::Match($PnpId, 'DEV_([0-9A-Fa-f]{4})')
    $sub   = [regex]::Match($PnpId, 'SUBSYS_([0-9A-Fa-f]{8})')
    $rev   = [regex]::Match($PnpId, 'REV_([0-9A-Fa-f]{2})')
    if ($ven.Success) { $out['VendorID']   = $ven.Groups[1].Value.ToUpper() }
    if ($dev.Success) { $out['DeviceID']   = $dev.Groups[1].Value.ToUpper() }
    if ($sub.Success) { $out['SubsysID']   = $sub.Groups[1].Value.ToUpper() }
    if ($rev.Success) { $out['RevisionID'] = $rev.Groups[1].Value.ToUpper() }
    if ($out['VendorID'] -and $out['DeviceID']) {
        $out['VEN_DEV'] = '{0}:{1}' -f $out['VendorID'], $out['DeviceID']
    }
    return $out
}

function Get-PciPath {
    <#
    从 LocationInformation 文字推算 OpenCore 需要的 PCI 路径。
    例："PCI bus 0, device 2, function 0" -> PciRoot(0x0)/Pci(0x2,0x0)
    注意：多级桥（尤其雷电挂载设备）推算可能不准，原始文本一并保留供人工核对。
    #>
    param([string]$Location, [string]$PnpId = '')
    $raw = $Location
    if (-not $Location -and $PnpId) {
        # WMI 有时不给 LocationInformation，退而从 Device ID 里抓 BUS/DEV/FUNC
        $m = [regex]::Match($PnpId, 'PCI\\VEN_.*?&BUS_([0-9A-Fa-f]+)&DEV_([0-9A-Fa-f]+)&FUNC_([0-9A-Fa-f]+)')
        if ($m.Success) {
            return [ordered]@{
                Raw   = $PnpId
                Path  = ('PciRoot(0x0)/Pci(0x{0},0x{1})' -f [Convert]::ToInt32($m.Groups[2].Value,16), [Convert]::ToInt32($m.Groups[3].Value,16))
                Note  = '由 DeviceID 推算'
            }
        }
    }
    if ($Location -match 'bus\s+(\d+).*?device\s+(\d+).*?function\s+(\d+)') {
        $b = [int]$matches[1]; $d = [int]$matches[2]; $f = [int]$matches[3]
        $path = if ($b -eq 0) {
            ('PciRoot(0x0)/Pci(0x{0:X},0x{1:X})' -f $d, $f)
        } else {
            ('PciRoot(0x0)/Pci(0x{0:X},0x0)/Pci(0x{1:X},0x{2:X})' -f $b, $d, $f)
        }
        return [ordered]@{ Raw = $raw; Path = $path; Note = '由 LocationInformation 推算，多级桥请人工核对' }
    }
    return [ordered]@{ Raw = $raw; Path = $null; Note = '无法推算，需查 IORegistry 或设备管理器' }
}

function ConvertFrom-Edid {
    <# 解析 EDID 二进制块，取制造商/产品码/生产日期/显示器名称(面板型号常藏在这里) #>
    param([byte[]]$Edid)
    $out = [ordered]@{}
    if (-not $Edid -or $Edid.Count -lt 128) { return $out }
    # EDID 头必须是 00 FF FF FF FF FF FF 00
    if ($Edid[0] -ne 0 -or $Edid[1] -ne 255) { $out['Warning'] = 'EDID 头无效'; return $out }
    # 制造商 ID：3 个 5bit 字符
    $mfg = ($Edid[8] -shl 8) -bor $Edid[9]
    $c1 = [char](64 + (($mfg -shr 10) -band 31))
    $c2 = [char](64 + (($mfg -shr 5) -band 31))
    $c3 = [char](64 + ($mfg -band 31))
    $out['Manufacturer'] = "$c1$c2$c3"
    $out['ProductCode']  = '0x{0:X4}' -f (($Edid[10] -bor ($Edid[11] -shl 8)))
    $out['Serial']       = ($Edid[12] -bor ($Edid[13] -shl 8) -bor ($Edid[14] -shl 16) -bor ($Edid[15] -shl 24))
    if ($Edid[17] -ge 5) { $out['ManufactureYear'] = 1990 + $Edid[17]; $out['ManufactureWeek'] = $Edid[16] }
    else { $out['ManufactureYear'] = '未知(旧格式)'; $out['ManufactureWeek'] = $Edid[16] }
    $out['EdidVersion'] = '{0}.{1}' -f $Edid[18], $Edid[19]

    # 遍历 4 个 18 字节描述符块，找显示器名称(Tag 0xFC)与最大时序
    $names = @()
    $timings = @()
    for ($off = 54; $off -le 125; $off += 18) {
        if ($off + 17 -ge $Edid.Count) { break }
        $tag = $Edid[$off + 3]
        if ($Edid[$off] -eq 0 -and $Edid[$off+1] -eq 0) {
            if ($tag -eq 0xFC -or $tag -eq 0xFE) {
                $s = ''
                for ($i = $off + 5; $i -le $off + 17; $i++) {
                    if ($Edid[$i] -eq 10 -or $Edid[$i] -eq 0) { break }
                    $s += [char]$Edid[$i]
                }
                if ($s.Trim()) { $names += $s.Trim() }
            }
        } else {
            # 详细时序：像素时钟(50MHz单位) 与 行/场有效像素
            $px = $Edid[$off] -bor ($Edid[$off+1] -shl 8)
            $hActive = $Edid[$off+2] -bor (($Edid[$off+4] -band 0xF0) -shl 4)
            $vActive = $Edid[$off+5] -bor (($Edid[$off+7] -band 0xF0) -shl 4)
            if ($px -gt 0 -and $hActive -gt 0 -and $vActive -gt 0) {
                $timings += ('{0}x{1} @ {2:N1}Hz' -f $hActive, $vActive, (($px * 100000) / (($hActive + 32) * ($vActive + 32))))
            }
        }
    }
    if ($names.Count)    { $out['DisplayNames'] = $names }
    if ($timings.Count)  { $out['DetailedTimings'] = $timings }
    return $out
}

function Get-RegSafe {
    <# 安全读注册表，失败返回空字符串 #>
    param([string]$Path, [string]$Name = '')
    try {
        if (-not (Test-Path -LiteralPath $Path)) { return '' }
        if ($Name) { return ,(Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name }
        return (Get-Item -LiteralPath $Path -ErrorAction Stop).GetValue('')
    } catch { return '' }
}

Write-Host '==== 黑苹果硬件信息采集 (Xiaomi Book Pro 14 2022) ====' -ForegroundColor Cyan
$report = [ordered]@{}
$report['Meta'] = [ordered]@{
    CollectedAt    = (Get-Date).ToString('o')
    Hostname       = $env:COMPUTERNAME
    User           = $env:USERNAME
    OSVersion      = [Environment]::OSVersion.VersionString
    ScriptVersion  = '1.0'
    Note           = ' PCI 路径由 WMI LocationInformation 推算，注入 DeviceProperties 前请交叉核对'
}

# ---------- 1. 系统 / 主板 / BIOS ----------
Write-Host '[1/11] 系统、主板、BIOS ...'
$cs   = Get-CimSafe 'Win32_ComputerSystem'
$bios = Get-CimSafe 'Win32_BIOS'
$bb   = Get-CimSafe 'Win32_BaseBoard'
$os   = Get-CimSafe 'Win32_OperatingSystem'
$report['System'] = [ordered]@{
    Manufacturer      = $cs.Manufacturer
    Model             = $cs.Model
    SystemType        = $cs.SystemType
    PCSystemType      = $cs.PCSystemType
    TotalMemoryGB     = if ($cs.TotalPhysicalMemory) { [math]::Round($cs.TotalPhysicalMemory / 1GB, 2) } else { $null }
    BIOSManufacturer  = $bios.Manufacturer
    BIOSVersion       = $bios.SMBIOSBIOSVersion
    BIOSReleaseDate   = $bios.ReleaseDate
    BIOSMajorRelease  = @($bios.BIOSVersion) -join '.'
    BaseboardProduct  = $bb.Product
    BaseboardVersion  = $bb.Version
    OSName            = $os.Caption
    OSBuild           = $os.BuildNumber
    OSArchitecture    = $os.OSArchitecture
}

# ---------- 2. CPU 与拓扑 ----------
Write-Host '[2/11] CPU 与核心拓扑 ...'
$cpus = @(Get-CimSafe 'Win32_Processor')
$cpuList = @()
foreach ($c in $cpus) {
    $cpuList += (($c | ConvertTo-Hashtable) + [ordered]@{
        Path_Lscpu_Equivalent = ('processor_id={0}; core={1}; thread={2}' -f $c.ProcessorId, $c.NumberOfCores, $c.NumberOfLogicalProcessors)
    })
}
$report['CPU'] = $cpuList

# ---------- 3. 内存条 ----------
Write-Host '[3/11] 内存条 ...'
$report['Memory'] = @(Get-CimSafe 'Win32_PhysicalMemory' | ConvertTo-Hashtable)

# ---------- 4. 显卡 + 显示器 + EDID ----------
Write-Host '[4/11] 显卡、显示器、EDID 面板信息 ...'
$vcs = @(Get-CimSafe 'Win32_VideoController')
$gpuList = @()
foreach ($v in $vcs) {
    $ids = Get-HardwareIdParts -PnpId $v.PNPDeviceID
    # 尝试从注册表拿显存/驱动细节
    $gpuList += (($v | Select-Object Name, AdapterRAM, DriverVersion, DriverDate, VideoProcessor,
        CurrentHorizontalResolution, CurrentVerticalResolution, CurrentRefreshRate,
        VideoModeDescription, PNPDeviceID, Status | ConvertTo-Hashtable) + $ids)
}
# 修正显存单位: WMI AdapterRAM 为字节, 换算为 MB
foreach ($g in $gpuList) { if ($g.AdapterRAM) { $g.AdapterRAM = [math]::Round($g.AdapterRAM / 1MB, 0) } }
$report['GraphicsControllers'] = $gpuList

# 显示器：WMI 类 + 注册表 EDID 两手抓
$monitors = @()
foreach ($m in @(Get-CimSafe 'Win32_DesktopMonitor')) {
    $monitors += ($m | Select-Object Name, ScreenHeight, ScreenWidth, PNPDeviceID, MonitorType, Status | ConvertTo-Hashtable)
}
$edidList = @()
try {
    $dispRoot = 'HKLM:\SYSTEM\CurrentControlSet\Enum\DISPLAY'
    if (Test-Path -LiteralPath $dispRoot) {
        Get-ChildItem -LiteralPath $dispRoot -ErrorAction SilentlyContinue | ForEach-Object {
            $vendorKey = $_.PSPath
            $vendor = Split-Path -Leaf $_.Name
            Get-ChildItem -LiteralPath $vendorKey -ErrorAction SilentlyContinue | ForEach-Object {
                $instance = Split-Path -Leaf $_.Name
                $paramsPath = Join-Path $_.PSPath 'Device Parameters'
                $blob = Get-RegSafe -Path $paramsPath -Name 'EDID'
                $parsed = if ($blob -is [byte[]]) { ConvertFrom-Edid -Edid $blob } else { [ordered]@{ Note = '未找到 EDID 二进制' } }
                $edidList += ([ordered]@{
                    DisplayKey  = $vendor
                    Instance    = $instance
                    Parsed      = $parsed
                })
            }
        }
    }
} catch { Write-Warning ("EDID 解析失败: {0}" -f $_.Exception.Message) }
$report['Monitors'] = $monitors
$report['EDID'] = $edidList

# WMI 显示器名称(部分机器比 EDID 更直观)
$wmiMon = @()
foreach ($m in @(Get-CimSafe 'WmiMonitorID' -Namespace 'root\wmi')) {
    $wmiMon += [ordered]@{
        Manufacturer = ($m.ManufacturerName | ForEach-Object { [char]$_ }) -join ''
        ProductCode  = ($m.ProductCodeID | ForEach-Object { [char]$_ }) -join ''
        Serial       = ($m.SerialNumberID | ForEach-Object { [char]$_ }) -join ''
        Week         = $m.WeekOfManufacture
        Year         = $m.YearOfManufacture
        Instance     = $m.InstanceName
    }
}
$report['WmiMonitorID'] = $wmiMon

# ---------- 5. 声卡 ----------
Write-Host '[5/11] 声卡 / 音频编解码 ...'
$audio = @()
foreach ($s in @(Get-CimSafe 'Win32_SoundDevice')) {
    $ids = Get-HardwareIdParts -PnpId $s.PNPDeviceID
    $audio += (($s | Select-Object Name, Manufacturer, PNPDeviceID, Status | ConvertTo-Hashtable) + $ids)
}
$report['AudioDevices'] = $audio

# ---------- 6. 网卡 / 蓝牙 ----------
Write-Host '[6/11] 网卡与蓝牙 ...'
$net = @()
foreach ($n in @(Get-CimSafe 'Win32_NetworkAdapter')) {
    if (-not $n.PNPDeviceID) { continue }
    $ids = Get-HardwareIdParts -PnpId $n.PNPDeviceID
    $net += (($n | Select-Object Name, AdapterType, Speed, MACAddress, PNPDeviceID, NetEnabled, Status | ConvertTo-Hashtable) + $ids)
}
$report['NetworkAdapters'] = $net
$bt = @()
foreach ($b in @(Get-CimSafe 'Win32_PnPEntity' -Filter "PNPClass='Bluetooth'")) {
    $bt += (($b | Select-Object Name, PNPDeviceID, Status | ConvertTo-Hashtable) + (Get-HardwareIdParts -PnpId $b.PNPDeviceID))
}
$report['Bluetooth'] = $bt

# ---------- 7. 存储 / NVMe ----------
Write-Host '[7/11] 存储控制器与磁盘 ...'
$disks = @()
foreach ($d in @(Get-CimSafe 'Win32_DiskDrive')) {
    $ids = Get-HardwareIdParts -PnpId $d.PNPDeviceID
    $disks += (($d | Select-Object Model, InterfaceType, MediaType, Size, FirmwareRevision, SerialNumber, PNPDeviceID, Status | ConvertTo-Hashtable) + $ids)
}
$report['DiskDrives'] = $disks
$report['PhysicalDisks'] = @(Get-CimSafe 'MSFT_PhysicalDisk' -Namespace 'root\microsoft\windows\storage' | ConvertTo-Hashtable)

# ---------- 8. 电池 / 电源 ----------
Write-Host '[8/11] 电池与电源 ...'
$batteries = @(Get-CimSafe 'Win32_Battery' | ConvertTo-Hashtable)
$batteryStatic = @(Get-CimSafe 'BatteryStaticData' -Namespace 'root\wmi' | ConvertTo-Hashtable)
$report['Battery'] = $batteries
$report['BatteryStaticData'] = $batteryStatic

# ---------- 9. 输入设备：触控板 / 触屏 / 键盘 ----------
Write-Host '[9/11] 触控板 / 触屏 / I2C 设备 ...'
$input = @()
$filterClasses = @('Mouse', 'HIDClass', 'Keyboard')
foreach ($cls in $filterClasses) {
    foreach ($p in @(Get-CimSafe 'Win32_PnPEntity' -Filter ("PNPClass='{0}'" -f $cls))) {
        $hidparts = Get-HardwareIdParts -PnpId $p.PNPDeviceID
        $input += (($p | Select-Object Name, PNPDeviceID, PNPClass, Manufacturer, Status, HardwareIDs | ConvertTo-Hashtable) + $hidparts)
    }
}
$report['InputDevices'] = $input

# ---------- 10. USB / 雷电 / 其他关键 PCI 设备 ----------
Write-Host '[10/11] USB 控制器 / 雷电 / 芯片组 / 全部 PCI 设备 ...'
$allPci = @()
foreach ($p in @(Get-CimSafe 'Win32_PnPEntity' -Filter "PNPClass='System' OR PNPClass='USBController' OR PNPClass='Net' OR PNPClass='Display' OR PNPClass='MEDIA' OR PNPClass='SCSIAdapter'")) {
    if ($p.PNPDeviceID -notmatch '^PCI\\') { continue }
    $ids = Get-HardwareIdParts -PnpId $p.PNPDeviceID
    $path = Get-PciPath -Location $p.LocationInformation -PnpId $p.PNPDeviceID
    $allPci += (($p | Select-Object Name, PNPClass, Manufacturer, PNPDeviceID, LocationInformation, HardwareIDs, Status | ConvertTo-Hashtable) + $ids + $path)
}
$report['PCIDevices'] = $allPci

# ---------- 11. ACPI 表 / 固件 ----------
Write-Host '[11/11] ACPI 表头与固件信息 ...'
$acpi = @()
try {
    $acpiRoot = 'HKLM:\HARDWARE\ACPI'
    foreach ($sub in @('DSDT', 'FADT', 'RSDT', 'XSDT')) {
        $p = Join-Path $acpiRoot $sub
        if (Test-Path -LiteralPath $p) {
            Get-ChildItem -LiteralPath $p -ErrorAction SilentlyContinue | ForEach-Object {
                $acpi += [ordered]@{
                    Table    = $sub
                    OEMID    = Split-Path -Leaf $_.Name
                    TableID  = (Get-ChildItem -LiteralPath $_.PSPath -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ','
                }
            }
        }
    }
} catch { Write-Warning ("ACPI 读取失败: {0}" -f $_.Exception.Message) }
$report['ACPITables'] = $acpi

# ---------- 汇总：黑苹果关键 ID 速查 ----------
Write-Host '汇总关键 ID ...'
$summary = [ordered]@{}
$summary['CPU'] = ($cpuList | Select-Object -First 1).Name
$summary['IGPU_VEN_DEV'] = @($gpuList | Where-Object { $_.VendorID -eq '8086' } | ForEach-Object { $_.VEN_DEV }) -join ', '
$summary['Audio_VEN_DEV'] = @($audio | ForEach-Object { $_.VEN_DEV }) -join ', '
$summary['WiFi_VEN_DEV'] = @($net | Where-Object { $_.Name -match 'Wi-Fi|Wireless|AX|CNVi' } | ForEach-Object { $_.VEN_DEV }) -join ', '
$summary['NVMe_Models'] = @($disks | ForEach-Object { $_.Model }) -join ' | '
$summary['PanelNames'] = @($edidList | ForEach-Object { $_.Parsed.DisplayNames } | Where-Object { $_ } | ForEach-Object { $_ -join ' ' }) -join ' | '
$summary['Brightness'] = '请选择最接近机型 SMBIOS 后自行核对'
$report['SummaryForHackintosh'] = $summary

# ---------- 输出 ----------
if (-not $OutputDir) {
    $scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
    $projectRoot = Split-Path -Parent $scriptDir
    $OutputDir = Join-Path $projectRoot '03_交付物/hardware-profile'
}
try {
    if (-not (Test-Path -LiteralPath $OutputDir)) { New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null }
} catch {
    Write-Error "无法创建输出目录: $OutputDir"; exit 1
}
$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$base = '{0}_{1}' -f $env:COMPUTERNAME, $stamp
$jsonPath = Join-Path $OutputDir ($base + '.json')
$txtPath  = Join-Path $OutputDir ($base + '.txt')

try {
    $json = $report | ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($jsonPath, $json, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("JSON 已写入: " + $jsonPath) -ForegroundColor Green
} catch { Write-Error ("JSON 写入失败: " + $_.Exception.Message) }

# TXT：把关键字段摊平，方便直接贴给我看
$lines = @()
$lines += '==== 黑苹果硬件信息摘要 (Xiaomi Book Pro 14 2022) ===='
$lines += ('采集时间: ' + $report['Meta'].CollectedAt)
$lines += ''
$lines += '--- 关键速查 ---'
$summary.Keys | ForEach-Object { $lines += ('{0}: {1}' -f $_, $summary[$_]) }
$lines += ''
$lines += '--- 系统 ---'
$report['System'].Keys | ForEach-Object { $lines += ('{0}: {1}' -f $_, $report['System'][$_]) }
$lines += ''
$lines += '--- CPU ---'
foreach ($c in $cpuList) { $lines += ('{0} | 核心 {1} | 线程 {2} | ProcessorId {3}' -f $c.Name, $c.NumberOfCores, $c.NumberOfLogicalProcessors, $c.ProcessorId) }
$lines += ''
$lines += '--- 显卡 (含 PCI 路径与 ID) ---'
foreach ($g in $gpuList) {
    $lines += ('{0} | {1} | 显存 {2}MB | 驱动 {3}' -f $g.Name, $g.VEN_DEV, $g.AdapterRAM, $g.DriverVersion)
    $lines += ('    PNP: {0}' -f $g.PNPDeviceID)
}
$lines += ''
$lines += '--- 显示器 EDID (面板型号关键) ---'
foreach ($e in $edidList) {
    $lines += ('{0} / {1}' -f $e.DisplayKey, $e.Instance)
    $e.Parsed.Keys | ForEach-Object { $lines += ('    {0}: {1}' -f $_, ($e.Parsed[$_] -join ', ')) }
}
$lines += ''
$lines += '--- 声卡 ---'
foreach ($a in $audio) { $lines += ('{0} | {1} | {2}' -f $a.Name, $a.VEN_DEV, $a.PNPDeviceID) }
$lines += ''
$lines += '--- 网卡 / 蓝牙 ---'
foreach ($n in $net) { $lines += ('{0} | {1} | MAC {2} | {3}' -f $n.Name, $n.VEN_DEV, $n.MACAddress, $n.PNPDeviceID) }
foreach ($b in $bt) { $lines += ('BT: {0} | {1} | {2}' -f $b.Name, $b.VEN_DEV, $b.PNPDeviceID) }
$lines += ''
$lines += '--- 存储 ---'
foreach ($d in $disks) { $lines += ('{0} | {1} | {2}GB | 固件 {3} | {4}' -f $d.Model, $d.InterfaceType, [math]::Round($d.Size/1GB,0), $d.FirmwareRevision, $d.VEN_DEV) }
$lines += ''
$lines += '--- 触控 / I2C 设备 ---'
foreach ($i in $input) { if ($i.Name -match 'touch|I2C|GXT|ELAN|Synaptics|precision|触控|触摸') { $lines += ('{0} | {1} | {2}' -f $i.Name, $i.VEN_DEV, $i.PNPDeviceID) } }
$lines += ''
$lines += '--- 全部 PCI 设备 (黑苹果驱动匹配核心) ---'
foreach ($p in $allPci) {
    $lines += ('{0} | {1} | {2} | 路径 {3}' -f $p.Name, $p.VEN_DEV, $p.PNPClass, $p.Path)
}
$lines += ''
$lines += '--- ACPI 表 ---'
foreach ($a in $acpi) { $lines += ('{0} | OEMID {1} | TableID {2}' -f $a.Table, $a.OEMID, $a.TableID) }
$lines += ''
$lines += ('完整结构化数据见同目录 JSON 文件: ' + (Split-Path -Leaf $jsonPath))
try {
    [System.IO.File]::WriteAllLines($txtPath, $lines, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("TXT 已写入: " + $txtPath) -ForegroundColor Green
} catch { Write-Error ("TXT 写入失败: " + $_.Exception.Message) }

Write-Host ''
Write-Host '==== 关键速查 ====' -ForegroundColor Cyan
$summary.Keys | ForEach-Object { Write-Host ("  {0}: {1}" -f $_, $summary[$_]) }
Write-Host ''
Write-Host '把生成的 .json 和 .txt 两个文件发回来，据此完善 EFI 方案。' -ForegroundColor Yellow
