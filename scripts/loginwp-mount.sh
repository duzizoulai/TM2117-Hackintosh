#!/bin/bash
TARGET=/System/Library/Wallpapers/.default
LOG=/var/log/loginwp.log
DEV=disk1s7
if mount | /usr/bin/grep -q " on $TARGET "; then
  echo "$(date '+%F %T') already mounted" >> "$LOG"; exit 0
fi
for i in $(seq 1 20); do
  if mount | /usr/bin/grep -q " on /Volumes/LoginWP "; then
    /usr/sbin/diskutil unmount force /Volumes/LoginWP >/dev/null 2>&1
  else
    break
  fi
  sleep 0.3
done
for i in $(seq 1 60); do
  if /sbin/mount_apfs -o ro "$DEV" "$TARGET" >> "$LOG" 2>&1; then
    echo "$(date '+%F %T') mounted $DEV -> $TARGET (try $i)" >> "$LOG"
    exit 0
  fi
  sleep 0.5
done
echo "$(date '+%F %T') mount FAILED" >> "$LOG"
exit 1
