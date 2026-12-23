#!/bin/bash
# 回滚「去掉 -disablegfxfirmware」实验：恢复实验前 config.plist（WhateverXe.kext 未改动）
# 用法： sudo bash ~/mibook-macos/scripts/rollback-no-disablegfxfirmware-test.sh
set -u
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

WS="$HOME/mibook-macos"
ESP_DEV=disk0s1
ESP_MNT=/Volumes/EFI-TM2117
BK="$WS/archive/efi-config-backups"
CFG="$ESP_MNT/EFI/OC/config.plist"
SRC="$BK/config-before-no-disablegfxfirmware-test-20261222.plist"

[ -f "$SRC" ] || { echo "缺少备份 $SRC"; exit 1; }

mkdir -p "$ESP_MNT"
if ! mount | grep -q " on $ESP_MNT "; then
  /usr/sbin/diskutil mount -mountPoint "$ESP_MNT" "/dev/$ESP_DEV" >/dev/null || { echo "ESP 挂载失败"; exit 1; }
fi

/bin/cp "$SRC" "$CFG"
/usr/bin/plutil -lint "$CFG"
echo "-- 恢复后的 boot-args:"
/usr/libexec/PlistBuddy -c "Print :NVRAM:Add:7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args" "$CFG"

sync
/usr/sbin/diskutil unmount "$ESP_DEV" >/dev/null 2>&1 || /usr/sbin/diskutil unmount "$ESP_MNT" >/dev/null 2>&1 || true
echo "回滚完成，请重启。"
