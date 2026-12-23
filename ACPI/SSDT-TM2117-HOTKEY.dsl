DefinitionBlock ("", "SSDT", 2, "TM2117", "HOTKEY02", 0x00000002)
{
    External (_SB_.PC00.WMID, DeviceObj)
    External (_SB_.PC00.WMID.XV20, MethodObj)
    External (_SB_.PC00.LPCB.PS2K, DeviceObj)

    Scope (\_SB_.PC00.WMID)
    {
        // 原机 DSDT/SSDT-12 中的 QV20 已由 OpenCore ACPI Patch 改名为 XV20，
        // 这里重新定义 QV20：把需要接管的热键转成 PS2 扫描码，其余事件原样转发。
        // 实测：F6=WMI event 1，F7=2，F8=3，F9=0x1B；F11 不走 WMI，由物理扫描码 0x64 直接处理。
        // 注意：注入码必须小于 0x80，否则会被 VoodooPS2 当作抬起键（bit7 是 up 标志）而丢弃。
        // Notify 0x04XX = 一次按下+抬起，XX 为扩展扫描码，对应 Custom ADB Map 的 e0XX
        Method (QV20, 1, Serialized)
        {
            If ((Arg0 == 0x01))
            {
                Notify (\_SB_.PC00.LPCB.PS2K, 0x0476)   // F6 -> e076=69 -> keycode 105 (F13) 显示器设置
            }
            ElseIf ((Arg0 == 0x02))
            {
                Notify (\_SB_.PC00.LPCB.PS2K, 0x0470)   // F7 -> e070=4F -> keycode 79 (F18) 区域截图
            }
            ElseIf ((Arg0 == 0x03))
            {
                Notify (\_SB_.PC00.LPCB.PS2K, 0x0472)   // F8 -> e072=40 -> keycode 64 (F17) 任务视图
            }
            ElseIf ((Arg0 == 0x1B))
            {
                Notify (\_SB_.PC00.LPCB.PS2K, 0x0473)   // F9 -> e073=6A -> keycode 106 (F16) 系统设置
            }

            XV20 (Arg0)
        }
    }
}
