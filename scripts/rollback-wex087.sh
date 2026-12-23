#!/bin/bash
# 回滚 0.9.0 外接显示实验：恢复系统 ESP 中 0.8.7(jkbuha S0ix + OLED) 的 WhateverXe.kext 与原 config.plist
# 用法： sudo bash ~/mibook-macos/scripts/rollback-wex087.sh
set -u
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

WS="$HOME/mibook-macos"
ESP_DEV=disk0s1
ESP_MNT=/Volumes/EFI-TM2117
BK="$WS/archive/efi-config-backups"
KEYS="$ESP_MNT/EFI/OC/Kexts"
CFG="$ESP_MNT/EFI/OC/config.plist"

mkdir -p "$ESP_MNT"
if ! mount | grep -q " on $ESP_MNT "; then
  /usr/sbin/diskutil mount -mountPoint "$ESP_MNT" "/dev/$ESP_DEV" >/dev/null || { echo "ESP 挂载失败"; exit 1; }
fi

if [ ! -d "$BK/WhateverXe-0.8.7-current.kext" ]; then
  echo "缺少备份 $BK/WhateverXe-0.8.7-current.kext"; exit 1
fi

/bin/rm -rf "$KEYS/WhateverXe.kext"
/usr/bin/ditto "$BK/WhateverXe-0.8.7-current.kext" "$KEYS/WhateverXe.kext"
for c in "$BK/config-before-wex090s0ix-test-20261222.plist" "$BK/config-before-wex090-test-20261222.plist"; do
  if [ -f "$c" ]; then /bin/cp "$c" "$CFG"; break; fi
done
/usr/bin/plutil -lint "$CFG"

echo "-- 恢复后的 WhateverXe 版本/哈希："
/usr/bin/plutil -p "$KEYS/WhateverXe.kext/Contents/Info.plist" | grep -E 'CFBundleVersion' | head -1
shasum -a 256 "$KEYS/WhateverXe.kext/Contents/MacOS/WhateverXe"

sync
/usr/sbin/diskutil unmount "$ESP_DEV" >/dev/null 2>&1 || /usr/sbin/diskutil unmount "$ESP_MNT" >/dev/null 2>&1 || true
echo "回滚完成，请重启。"
