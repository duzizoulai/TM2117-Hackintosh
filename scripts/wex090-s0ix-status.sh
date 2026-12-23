#!/bin/bash
# 查看 0.9.0+S0ix 版 WhateverXe 的运行状态与睡眠记录（只读）
echo "== 加载的 WhateverXe =="
kmutil showloaded --list-only 2>/dev/null | grep WhateverXe
echo
echo "== 显示器 =="
system_profiler SPDisplaysDataType 2>/dev/null | grep -E 'Resolution|Online|Connection Type|Displays:|^ {8}[^ ]' | head -12
echo
echo "== WEX/S0ix 关键属性 =="
ioreg -lw0 2>/dev/null | grep -E '"(WEXDisplay13DC9PwrOffReady|TGLCSBRecheckReady|WEXLidProbeReady|WEXPanelTimingReady|XELPVideoIRQReady|WhateverXeForceWakeIRQProtected|TGLHostObservationRouted|WhateverXeNoCCS)" = ' | sed 's/^ *//' | sort -u
echo
echo "== GPU 利用率/提交计数 =="
ioreg -lw0 -r -c IntelAccelerator 2>/dev/null | grep -oE '"(Device Utilization %|Device Utilization % at cur p-state|fSubmissionsSinceLastCheck|SchedulerFallbackOnFirmwareFail)"=[^,}]*' | sort -u
echo
echo "== VoodooInput 实例数（正常=2） =="
ioreg -lw0 2>/dev/null | grep -c '+-o VoodooInput '
echo
echo "== 最近睡眠/唤醒事件 =="
pmset -g log 2>/dev/null | grep -E 'Entering Sleep|Wake from' | tail -6
echo
echo "== 电池 raw 容量 =="
ioreg -r -c AppleSmartBattery 2>/dev/null | grep -E 'AppleRaw(Current|Max)Capacity' | head -4
echo
echo "== 登录壁纸挂载 =="
mount | grep 'Wallpapers/.default' || echo "未挂载"
