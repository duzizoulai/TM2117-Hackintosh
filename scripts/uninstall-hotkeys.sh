#!/bin/bash
set -euo pipefail

LABEL="com.tm2117.hotkeys"
BIN_DIR="$HOME/Library/Application Support/TM2117Hotkeys"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
LOG="$HOME/Library/Logs/tm2117-hotkeys.log"

launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
rm -f "$PLIST"
rm -rf "$BIN_DIR"
rm -f "$LOG"
echo "已卸载 ${LABEL}"
