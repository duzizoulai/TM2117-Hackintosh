#!/bin/bash
# 完整回滚「登录壁纸 4:2:0 替换」方案 + 清理本项目留下的临时守护进程
# 用法： sudo bash scripts/uninstall-loginwp.sh
set -u
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

TARGET=/System/Library/Wallpapers/.default
VOL=LoginWP

UUID=$(/usr/sbin/diskutil info -plist "$VOL" 2>/dev/null | /usr/bin/plutil -extract VolumeUUID raw - 2>/dev/null || true)

echo "== 1) 停止并移除挂载守护进程 =="
/usr/bin/launchctl bootout system/com.tm2117.loginwp 2>/dev/null && echo "  bootout ok"
/bin/rm -f /Library/LaunchDaemons/com.tm2117.loginwp.plist /usr/local/bin/loginwp-mount.sh
echo "  plist/脚本已删除"

echo "== 2) 卸载覆盖挂载 =="
/usr/sbin/diskutil unmount "$TARGET" 2>/dev/null && echo "  已卸载 $TARGET"
mount | /usr/bin/grep -q " on $TARGET " && echo "  ⚠ 仍处于挂载状态，请手动检查" || echo "  目标目录已恢复原始内容"

echo "== 3) 清理 /etc/fstab 中的 noauto 行 =="
if [ -f /etc/fstab ] && [ -n "${UUID:-}" ]; then
  /usr/bin/grep -v "$UUID" /etc/fstab > /tmp/fstab.new.$$ 2>/dev/null || true
  /bin/mv /tmp/fstab.new.$$ /etc/fstab
  echo "  已移除 UUID=$UUID 的行"
fi
echo "--- 当前 /etc/fstab"; /bin/cat /etc/fstab 2>/dev/null

echo "== 4) 删除 APFS 卷 $VOL =="
/usr/sbin/diskutil apfs deleteVolume "$VOL" 2>&1 | tail -2

echo "== 5) 清理临时抓取守护进程（本项目调试用，可安全删除）=="
for L in com.tm2117.greenbarcapture com.tm2117.logincapture; do
  /usr/bin/launchctl bootout "system/$L" 2>/dev/null && echo "  bootout $L"
  /bin/rm -f "/Library/LaunchDaemons/$L.plist"
done
/bin/rm -f /usr/local/bin/login-capture.sh /usr/local/bin/greenbar-capture.sh
/bin/rm -rf /Users/Shared/login-capture /Users/Shared/greenbar-capture
echo "  临时抓取目录与脚本已删除"

echo
echo "== 6) 验证 =="
/usr/bin/mount | /usr/bin/grep -i "Wallpapers/.default" && echo "  ⚠ 仍挂载" || echo "  未挂载（已恢复系统原文件）"
/bin/ls -la "$TARGET" 2>/dev/null | head -5
/usr/sbin/diskutil list disk1 2>/dev/null | /usr/bin/grep -i "$VOL" || echo "  卷 $VOL 已删除"
echo
echo "回滚完成。登录界面会恢复为系统原始 HEIC（绿条会回来）。"
