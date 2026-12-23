#!/bin/bash
# 恢复「睡眠耗电验证」期间的临时改动 + 清理临时调试残留 + 拆除 LoginWP 登录壁纸方案 + 三码复核
# 用法： sudo bash ~/mibook-macos/scripts/restore-after-sleep-test.sh
set -u
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

WS="$HOME/mibook-macos"
ESP_DEV=disk0s1
ESP_MNT=/Volumes/EFI-TM2117
CFG="$ESP_MNT/EFI/OC/config.plist"
TARGET=/System/Library/Wallpapers/.default
VOL=LoginWP
BAPATH=":NVRAM:Add:7C436110-AB2A-4BBB-A880-FE41995C9F82:boot-args"

echo "== A. 恢复 pmset（睡眠耗电验证期间改动的项）=="
/usr/bin/pmset -a lidwake 1
/usr/bin/pmset -a womp 1
/usr/bin/pmset -a ttyskeepawake 1
/usr/bin/pmset -g | grep -E '^(lidwake|womp|ttyskeepawake)'

echo
echo "== B. 挂载系统 ESP 并恢复 boot-args（加回 -tgldmic）=="
mkdir -p "$ESP_MNT"
if ! mount | grep -q " on $ESP_MNT "; then
  /usr/sbin/diskutil mount -mountPoint "$ESP_MNT" "/dev/$ESP_DEV" >/dev/null || { echo "ESP 挂载失败"; exit 1; }
fi
[ -f "$CFG" ] || { echo "未找到 $CFG"; exit 1; }
mkdir -p "$WS/archive/efi-config-backups"
BK="$WS/archive/efi-config-backups/config-before-restore-20261222.plist"
cp "$CFG" "$BK"
echo "已备份当前 config -> $BK"

CUR=$(/usr/libexec/PlistBuddy -c "Print $BAPATH" "$CFG")
echo "修改前 boot-args: $CUR"
if [[ " $CUR " == *" -tgldmic "* ]]; then
  echo "-tgldmic 已存在，无需修改"
else
  if [[ " $CUR " == *" itlwm_he=1 "* ]]; then
    NEW="${CUR/ itlwm_he=1/ -tgldmic itlwm_he=1}"
  else
    NEW="$CUR -tgldmic"
  fi
  /usr/libexec/PlistBuddy -c "Set $BAPATH $NEW" "$CFG"
fi
/usr/bin/plutil -lint "$CFG"
echo "修改后 boot-args: $(/usr/libexec/PlistBuddy -c "Print $BAPATH" "$CFG")"

OCV="$WS/archive/doubao/TM2117-离线资料/工具/ocvalidate/ocvalidate"
if [ -x "$OCV" ]; then
  echo "-- ocvalidate:"
  "$OCV" "$CFG" 2>&1 | tail -3
fi

echo
echo "== C. 三码复核（ESP config.plist）=="
/usr/bin/python3 - "$CFG" <<'PY'
import plistlib, sys
cfg = plistlib.load(open(sys.argv[1], 'rb'))
g = cfg['PlatformInfo']['Generic']
for k in ['SystemProductName', 'SystemSerialNumber', 'MLB', 'SystemUUID', 'ROM']:
    v = g.get(k)
    if isinstance(v, bytes):
        v = v.hex()
    print(f"  {k} = {v}")
PY

sync
/usr/sbin/diskutil unmount "$ESP_DEV" >/dev/null 2>&1 || /usr/sbin/diskutil unmount "$ESP_MNT" >/dev/null 2>&1 || echo "⚠ ESP 卸载失败，请手动卸载 $ESP_MNT"
mount | grep -q " on $ESP_MNT " && echo "⚠ ESP 仍挂载" || echo "ESP 已卸载"

echo
echo "== D. 清理临时调试守护进程与残留 =="
for L in com.tm2117.greenbarcapture com.tm2117.logincapture; do
  /bin/launchctl bootout "system/$L" 2>/dev/null || true
  /bin/rm -f "/Library/LaunchDaemons/$L.plist"
  echo "  已移除 $L"
done
/bin/rm -f /usr/local/bin/greenbar-capture.sh /usr/local/bin/login-capture.sh
/bin/rm -rf /Users/Shared/greenbar-capture /Users/Shared/login-capture
echo "  已删除 capture 脚本与 /Users/Shared 抓取目录"

echo
echo "== E. 拆除 LoginWP 登录壁纸方案 =="
/bin/bash "$WS/scripts/uninstall-loginwp.sh"

# 兜底：若目标仍被占用导致卸载/删卷失败，强制处理
if /usr/bin/mount | /usr/bin/grep -q " on $TARGET "; then
  echo "-- 强制卸载 $TARGET"
  /usr/sbin/diskutil unmount force "$TARGET" || true
fi
if /usr/sbin/diskutil list | /usr/bin/grep -q " $VOL "; then
  /usr/sbin/diskutil apfs deleteVolume "$VOL" || true
fi
WP_UUID=$(/usr/sbin/diskutil info -plist "$VOL" 2>/dev/null | /usr/bin/plutil -extract VolumeUUID raw - 2>/dev/null || true)
if [ -n "${WP_UUID:-}" ] && /usr/bin/grep -q "$WP_UUID" /etc/fstab 2>/dev/null; then
  /usr/bin/grep -v "$WP_UUID" /etc/fstab > /tmp/fstab.new.$$ && /bin/mv /tmp/fstab.new.$$ /etc/fstab
  echo "-- 已清理 /etc/fstab 残留行"
fi

echo
echo "== F. 汇总验证 =="
echo "-- pmset:"; /usr/bin/pmset -g | grep -E '^(lidwake|womp|ttyskeepawake)'
echo "-- /etc/fstab:"; /bin/cat /etc/fstab 2>/dev/null || true
echo "-- Wallpapers/.default:"; /usr/bin/mount | grep "Wallpapers/.default" && echo "⚠ 仍挂载" || echo "未挂载（系统原文件）"
/bin/ls -la "$TARGET/DefaultAerial.heic" 2>/dev/null || true
echo "-- 残留检查:"
/bin/ls /Library/LaunchDaemons 2>/dev/null | grep -i tm2117 || echo "  /Library/LaunchDaemons 无 tm2117 残留"
/bin/ls /usr/local/bin 2>/dev/null | grep -iE 'capture|loginwp' || echo "  /usr/local/bin 无 capture/loginwp 残留"
/usr/sbin/diskutil list 2>/dev/null | grep -i "$VOL" || echo "  LoginWP 卷已删除"
echo
echo "完成。请重启一次使 boot-args(-tgldmic) 生效，并在重启后用以下命令确认内置麦："
echo "  ioreg -r -c TGLDmic -d 1 -w0 | grep -E 'BootResult|TGLDmicPhase'   # 期望 TGLDmicPhase = 4"
