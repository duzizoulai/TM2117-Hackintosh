#!/bin/bash
# 修复「LoginWP 卷被自动挂到 /Volumes，导致替换从未生效」的问题
# 用法： sudo bash scripts/fix-loginwp.sh
set -e
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

TARGET=/System/Library/Wallpapers/.default
VOL=LoginWP
INFO=$(/usr/sbin/diskutil info -plist "$VOL" 2>/dev/null || true)
DEV=$(printf '%s' "$INFO" | /usr/bin/plutil -extract DeviceIdentifier raw - 2>/dev/null || echo disk1s7)
UUID=$(printf '%s' "$INFO" | /usr/bin/plutil -extract VolumeUUID raw - 2>/dev/null || true)
echo "device=$DEV uuid=$UUID"

echo "== 1) 写入 /etc/fstab 禁止该卷自动挂载 =="
touch /etc/fstab
if [ -n "$UUID" ] && ! /usr/bin/grep -q "$UUID" /etc/fstab; then
  echo "UUID=$UUID none apfs ro,noauto 0 0" >> /etc/fstab
fi
cat /etc/fstab

echo "== 2) 更新开机挂载脚本（先卸掉自动挂载，再精确挂到目标路径）=="
cat > /usr/local/bin/loginwp-mount.sh <<EOS
#!/bin/bash
TARGET=$TARGET
LOG=/var/log/loginwp.log
DEV=$DEV
if mount | /usr/bin/grep -q " on \$TARGET "; then
  echo "\$(date '+%F %T') already mounted" >> "\$LOG"; exit 0
fi
for i in \$(seq 1 20); do
  if mount | /usr/bin/grep -q " on /Volumes/$VOL "; then
    /usr/sbin/diskutil unmount force /Volumes/$VOL >/dev/null 2>&1
  else
    break
  fi
  sleep 0.3
done
for i in \$(seq 1 60); do
  if /sbin/mount_apfs -o ro "\$DEV" "\$TARGET" >> "\$LOG" 2>&1; then
    echo "\$(date '+%F %T') mounted \$DEV -> \$TARGET (try \$i)" >> "\$LOG"
    exit 0
  fi
  sleep 0.5
done
echo "\$(date '+%F %T') mount FAILED" >> "\$LOG"
exit 1
EOS
/bin/chmod 755 /usr/local/bin/loginwp-mount.sh

echo "== 3) 立即验证（卸掉 /Volumes 下的自动挂载，再挂到目标）=="
/usr/sbin/diskutil unmount force "/Volumes/$VOL" >/dev/null 2>&1 || true
/sbin/mount_apfs -o ro "$DEV" "$TARGET" || { echo "mount_apfs 失败"; exit 1; }
mount | /usr/bin/grep "$TARGET"
echo "--- 目标目录内容（DefaultAerial.heic 应为 1155856）"
/bin/ls -la "$TARGET"

echo
echo "== 4) 重新注册守护进程 =="
/usr/bin/launchctl bootout system/com.tm2117.loginwp 2>/dev/null || true
/usr/bin/launchctl bootstrap system /Library/LaunchDaemons/com.tm2117.loginwp.plist 2>/dev/null || true
echo "完成。回滚：sudo diskutil unmount $TARGET && sudo sed -i '' '/LoginWP/d' /etc/fstab && sudo launchctl bootout system/com.tm2117.loginwp"
