#!/bin/bash
# TM2117 键盘快捷键守护：把键盘上的特殊键映射为 macOS 功能。
# 触发链路：ACPI SSDT 注入 PS2 deadkey -> VoodooPS2Keyboard Custom ADB Map -> keycode -> 本守护执行 keymap.json 中的命令。
# 当前映射：
#   keycode 104 (小爱键) -> 打开 Siri
#   keycode 79  (F7)     -> 区域截图保存到桌面（screencapture -i）
#   keycode 80  (F11)    -> 全屏截图保存到桌面（F11 为 PrintScreen 扩展扫描码 E0 37，非 WMI）
#   keycode 105 (F6)     -> 打开显示器设置（投屏）
#   keycode 64  (F8)     -> 任务视图 / Mission Control
#   keycode 106 (F9)     -> 打开系统设置
# Fn+F7 仍为普通 F7（keycode 98），不绑定动作；F12 无任何键盘事件，不可映射。
# 注意：不能用 107(F14)/113(F15) 作载体，它们同时是 macOS 的亮度−/亮度+，会误触发 BrightnessKeys。
# 以后增删按键只需修改 keymap.json 并重启守护（launchctl kickstart -k），无需重编译、无需重新授权 TCC。
# 用户级安装，不需要 sudo。二进制做 ad-hoc 签名，需在系统设置授权“输入监控 + 辅助功能 + 屏幕录制”。

set -euo pipefail

LABEL="com.tm2117.hotkeys"
BIN_DIR="$HOME/Library/Application Support/TM2117Hotkeys"
BIN="$BIN_DIR/hotkeys"
KEYMAP="$BIN_DIR/keymap.json"
AGENT_DIR="$HOME/Library/LaunchAgents"
PLIST="$AGENT_DIR/$LABEL.plist"
LOG_DIR="$HOME/Library/Logs"
LOG="$LOG_DIR/tm2117-hotkeys.log"
OLD_LABEL="com.tm2117.xiaoai-siri"

mkdir -p "$BIN_DIR" "$AGENT_DIR" "$LOG_DIR"

# 清理旧的单键守护（小爱键专用版）
launchctl bootout "gui/$(id -u)/$OLD_LABEL" 2>/dev/null || true
rm -f "$AGENT_DIR/$OLD_LABEL.plist"
rm -rf "$HOME/Library/Application Support/XiaoAiSiri"
rm -f "$LOG_DIR/xiaoai-siri.log"

TMP_SWIFT="$(mktemp /tmp/tm2117-hotkeys.XXXXXX.swift)"
TMP_BIN="$(mktemp /tmp/tm2117-hotkeys.XXXXXX)"
cleanup() { rm -f "$TMP_SWIFT" "$TMP_BIN"; }
trap cleanup EXIT

cat > "$TMP_SWIFT" <<'SWIFT'
import Cocoa
import ApplicationServices

var eventTap: CFMachPort?
let keymapPath = NSHomeDirectory() + "/Library/Application Support/TM2117Hotkeys/keymap.json"
var lastFired: [Int: Date] = [:]
let debounce: TimeInterval = 0.6

func loadKeymap() -> [Int: String] {
    guard let data = FileManager.default.contents(atPath: keymapPath),
          let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
        return [:]
    }
    var map: [Int: String] = [:]
    for (k, v) in obj {
        if let code = Int(k), let cmd = v as? String { map[code] = cmd }
    }
    return map
}

func log(_ s: String) {
    FileHandle.standardError.write((s + "\n").data(using: .utf8)!)
}

let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

if !CGPreflightListenEventAccess() {
    _ = CGRequestListenEventAccess()
}
let listenOK = CGPreflightListenEventAccess()
let axOK = AXIsProcessTrusted()
log("hotkeys: starting (listen=\(listenOK), ax=\(axOK), keys=\(loadKeymap().count))")

guard let tap = CGEvent.tapCreate(
    tap: .cgSessionEventTap,
    place: .headInsertEventTap,
    options: .listenOnly,
    eventsOfInterest: mask,
    callback: { _, type, event, _ in
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let t = eventTap { CGEvent.tapEnable(tap: t, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        if type == .keyDown {
            let kc = Int(event.getIntegerValueField(.keyboardEventKeycode))
            let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
            if !isRepeat {
                let now = Date()
                if let last = lastFired[kc], now.timeIntervalSince(last) < debounce {
                    return Unmanaged.passUnretained(event)
                }
                if let cmd = loadKeymap()[kc] {
                    lastFired[kc] = now
                    log("hotkeys: key \(kc) -> \(cmd)")
                    let p = Process()
                    p.executableURL = URL(fileURLWithPath: "/bin/sh")
                    p.arguments = ["-c", cmd]
                    try? p.run()
                }
            }
        }
        return Unmanaged.passUnretained(event)
    },
    userInfo: nil
) else {
    log("hotkeys: CGEvent tapCreate failed (check Input Monitoring permission)")
    exit(1)
}

eventTap = tap
let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
CGEvent.tapEnable(tap: tap, enable: true)
CFRunLoopRun()
SWIFT

swiftc -O "$TMP_SWIFT" -o "$TMP_BIN"
install -m 755 "$TMP_BIN" "$BIN"
codesign --force --sign - --identifier "$LABEL" "$BIN" >/dev/null 2>&1 || true

cat > "$KEYMAP" <<'JSON'
{
  "104": "/usr/bin/open -b com.apple.Siri",
  "79": "screencapture -i -x -t png \"$HOME/Desktop/Screenshot $(date '+%Y-%m-%d at %H.%M.%S').png\"",
  "80": "screencapture -x -t png \"$HOME/Desktop/Screenshot $(date '+%Y-%m-%d at %H.%M.%S').png\"",
  "105": "/usr/bin/open 'x-apple.systempreferences:com.apple.Displays-Settings.extension'",
  "64": "/usr/bin/open -b com.apple.exposelauncher",
  "106": "/usr/bin/open -b com.apple.systempreferences"
}
JSON
python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$KEYMAP"

cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>${LABEL}</string>
    <key>ProgramArguments</key>
    <array>
        <string>${BIN}</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>ThrottleInterval</key>
    <integer>10</integer>
    <key>LimitLoadToSessionType</key>
    <string>Aqua</string>
    <key>StandardOutPath</key>
    <string>${LOG}</string>
    <key>StandardErrorPath</key>
    <string>${LOG}</string>
</dict>
</plist>
PLIST

plutil -lint "$PLIST" >/dev/null

UID_NUM="$(id -u)"
launchctl bootout "gui/${UID_NUM}/${LABEL}" 2>/dev/null || true
rm -f "$LOG"
launchctl bootstrap "gui/${UID_NUM}" "$PLIST"
sleep 1

echo "Installed: $BIN"
echo "Keymap:    $KEYMAP"
echo "LaunchAgent: $PLIST"
echo "CDHash: $(codesign -dv --verbose=4 "$BIN" 2>&1 | awk -F= '/^CDHash=/{print $2}')"
echo "--- launchctl ---"
launchctl print "gui/${UID_NUM}/${LABEL}" | grep -E 'state =|pid =|last exit code' || true
echo "--- log ---"
if [ -s "$LOG" ]; then cat "$LOG"; else echo "(empty)"; fi
echo
echo "如果这是首次安装或刚重新编译过二进制，请到 系统设置 > 隐私与安全性，给下面的路径重新授予“输入监控 + 辅助功能 + 屏幕录制”（先删除旧条目再添加）："
echo "  $BIN"
echo "只改 keymap.json 不改二进制时无需重新授权，重启守护即可：launchctl kickstart -k gui/${UID_NUM}/${LABEL}"
