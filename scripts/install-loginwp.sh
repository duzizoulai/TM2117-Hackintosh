#!/bin/bash
# 安装「登录壁纸替换镜像」开机挂载（用户已批准的高风险可逆方案）
# 用法： sudo bash ~/mibook-macos/scripts/install-loginwp.sh
set -e
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

TARGET=/System/Library/Wallpapers/.default
VOL=LoginWP

INFO=$(/usr/sbin/diskutil info -plist "$VOL" 2>/dev/null || true)
DEV=$(printf '%s' "$INFO" | /usr/bin/plutil -extract DeviceIdentifier raw - 2>/dev/null || true)
UUID=$(printf '%s' "$INFO" | /usr/bin/plutil -extract VolumeUUID raw - 2>/dev/null || true)
if [ -z "$DEV" ] || [ -z "$UUID" ]; then
  echo "未找到 APFS 卷 $VOL（需先创建该卷）"; exit 1
fi
echo "device=$DEV uuid=$UUID"

echo "== 1) 写入 /etc/fstab 禁止该卷自动挂载 =="
touch /etc/fstab
if ! /usr/bin/grep -q "$UUID" /etc/fstab; then
  echo "UUID=$UUID none apfs ro,noauto 0 0" >> /etc/fstab
fi
cat /etc/fstab

echo "== 2) 安装挂载脚本与 LaunchDaemon =="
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
chmod 755 /usr/local/bin/loginwp-mount.sh

cat > /Library/LaunchDaemons/com.tm2117.loginwp.plist <<'EOP'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key><string>com.tm2117.loginwp</string>
	<key>ProgramArguments</key>
	<array><string>/bin/bash</string><string>/usr/local/bin/loginwp-mount.sh</string></array>
	<key>RunAtLoad</key><true/>
	<key>ProcessType</key><string>Interactive</string>
</dict>
</plist>
EOP
chmod 644 /Library/LaunchDaemons/com.tm2117.loginwp.plist
plutil -lint /Library/LaunchDaemons/com.tm2117.loginwp.plist

echo "== 3) 立即验证（卸掉 /Volumes 下的自动挂载，再挂到目标）=="
/usr/sbin/diskutil unmount force "/Volumes/$VOL" >/dev/null 2>&1 || true
/sbin/mount_apfs -o ro "$DEV" "$TARGET" || { echo "mount_apfs 失败"; exit 1; }
mount | /usr/bin/grep "$TARGET"
echo "--- 目标目录内容（DefaultAerial.heic 应为 4:2:0 版本，约 786KB）"
ls -la "$TARGET"

echo "== 4) 卸载并交给开机守护进程 =="
diskutil unmount "$TARGET" || true
ls -la "$TARGET"

echo "== 5) 注册守护进程 =="
launchctl bootout system/com.tm2117.loginwp 2>/dev/null || true
launchctl bootstrap system /Library/LaunchDaemons/com.tm2117.loginwp.plist || true

echo
echo "完成。回滚方式："
echo "  sudo launchctl bootout system/com.tm2117.loginwp"
echo "  sudo rm -f /Library/LaunchDaemons/com.tm2117.loginwp.plist /usr/local/bin/loginwp-mount.sh"
echo "  sudo diskutil unmount /System/Library/Wallpapers/.default"
echo "  sudo diskutil apfs deleteVolume LoginWP"
