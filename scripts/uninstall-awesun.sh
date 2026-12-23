#!/bin/bash
# 彻底卸载 AweSun（向日葵）
# 用法： sudo bash ~/mibook-macos/uninstall-awesun.sh
set -u
[ "$(id -u)" = "0" ] || { echo "请用 sudo 运行"; exit 1; }

CUSER=$(stat -f %Su /dev/console)
CUID=$(id -u "$CUSER" 2>/dev/null || echo 501)
echo "控制台用户: $CUSER (uid=$CUID)"

echo "== 1) 停止并注销所有服务 =="
for L in com.oray.awesun.service com.oray.awesun.helper; do
  launchctl bootout "system/$L" 2>/dev/null && echo "  bootout system/$L ok"
done
for L in com.oray.awesun.client.startup com.oray.awesun.desktopagent; do
  launchctl bootout "gui/$CUID/$L" 2>/dev/null && echo "  bootout gui/$L ok"
done

echo "== 2) 结束残留进程 =="
pkill -f "/Applications/AweSun.app" 2>/dev/null && echo "  已结束 AweSun 进程"
sleep 1
pkill -9 -f "/Applications/AweSun.app" 2>/dev/null || true

echo "== 3) 删除 LaunchDaemon / LaunchAgent 定义 =="
rm -f /Library/LaunchDaemons/com.oray.awesun.plist \
      /Library/LaunchDaemons/com.oray.awesun.helper.plist \
      /Library/LaunchAgents/com.oray.awesun.startup.plist \
      /Library/LaunchAgents/com.oray.awesun.agent.plist
echo "  done"

echo "== 4) 删除主程序与驱动 =="
rm -rf /Applications/AweSun.app
rm -rf "/Library/Application Support/AweSun" "/Library/Application Support/Oray"
rm -rf /Library/Audio/Plug-Ins/HAL/OrayVirtualAudioDevice.driver.disabled
echo "  done"

echo "== 5) 清理用户级残留 =="
U_HOME=$(dscl . -read "/Users/$CUSER" NFSHomeDirectory 2>/dev/null | awk '{print $2}')
[ -n "${U_HOME:-}" ] || U_HOME="/Users/$CUSER"
rm -rf "$U_HOME/Library/Application Support/Oray" \
       "$U_HOME/Library/Application Support/com.oray.sunlogin.macclient" \
       "$U_HOME/Library/Caches/com.oray.sunlogin.macclient" \
       "$U_HOME/Library/Preferences/com.oray.sunlogin.macclient.plist"
rm -rf "$U_HOME/Library/Logs/AweSun" "$U_HOME/Library/Logs/Oray" "$U_HOME/Library/Logs/Sunlogin" 2>/dev/null
echo "  done"

echo "== 6) 注销安装收据 =="
pkgutil --forget com.oray.sunlogin.macclient 2>/dev/null && echo "  forgot macclient"
pkgutil --forget com.oray.sunlogin.MacVirtualAudioDevice 2>/dev/null && echo "  forgot audio"

echo "== 7) 重启音频服务（刷新声音设备列表）=="
killall coreaudiod 2>/dev/null && echo "  coreaudiod restarted"

echo
echo "== 8) 验证 =="
echo "-- launchctl:"; launchctl list 2>/dev/null | grep -iE "oray|awesun" || echo "   (无残留)"
echo "-- 进程:"; ps aux | grep -iE "AweSun|oray" | grep -v grep | awk '{print "   "$2, $11}' || true
echo "-- 文件:"
for p in /Applications/AweSun.app /Library/LaunchDaemons/com.oray.awesun.plist \
         /Library/LaunchDaemons/com.oray.awesun.helper.plist \
         /Library/LaunchAgents/com.oray.awesun.startup.plist \
         /Library/LaunchAgents/com.oray.awesun.agent.plist \
         /Library/Audio/Plug-Ins/HAL/OrayVirtualAudioDevice.driver.disabled; do
  [ -e "$p" ] && echo "   仍存在: $p" || echo "   已删除: $p"
done
echo
echo "卸载完成。可回滚：需要时重新安装 AweSun 官方包即可。"
