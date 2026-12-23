#!/bin/bash
# 生成登录界面 4:2:0 壁纸素材（本机替代成品分发，避免重新分发 Apple 系统壁纸）
#
# 背景：系统默认登录壁纸 DefaultAerial.heic 是 HEVC 4:4:4，本机 Iris Xe + WhateverXe
#      的 CoreImage/Metal 路径渲染 4:4:4 时色度采样错误，出现竖/横绿条与偏蓝。
#      把壁纸重编码为 4:2:0 并只读挂载，即可规避（见 docs/login-greenbar.md）。
#
# 用法：
#   bash scripts/make-loginwp-assets.sh [输出目录]
#   默认输出到 ./loginwp-assets，生成 DefaultAerial.heic（4:2:0）与 DefaultAerial.jpg（JPEG 回落）
#
# 生成后把两个文件拷进 LoginWP 卷，再执行 scripts/install-loginwp.sh 完成部署。

set -euo pipefail

SRC="/System/Library/Wallpapers/.default/DefaultAerial.heic"
OUT="${1:-$PWD/loginwp-assets}"

if [ ! -f "$SRC" ]; then
  echo "找不到系统壁纸：$SRC" >&2
  echo "若系统版本不同，请先确认实际路径（ls /System/Library/Wallpapers/.default/）" >&2
  exit 1
fi

mkdir -p "$OUT"
TMP="$OUT/.tmp-defaultaerial.png"

echo "-- 解码系统壁纸为 PNG"
/usr/bin/sips -s format png "$SRC" --out "$TMP" >/dev/null

echo "-- 重编码为 HEIC（4:2:0）"
/usr/bin/sips -s format heic -s formatOptions 50 "$TMP" --out "$OUT/DefaultAerial.heic" >/dev/null

echo "-- 生成 JPEG 回落"
/usr/bin/sips -s format jpeg -s formatOptions 85 "$TMP" --out "$OUT/DefaultAerial.jpg" >/dev/null

rm -f "$TMP"

HEIC_SIZE=$(/usr/bin/stat -f%z "$OUT/DefaultAerial.heic")
JPG_SIZE=$(/usr/bin/stat -f%z "$OUT/DefaultAerial.jpg")

echo "-- 完成"
/usr/bin/printf 'DefaultAerial.heic  %s B\n' "$HEIC_SIZE"
/usr/bin/printf 'DefaultAerial.jpg   %s B\n' "$JPG_SIZE"
echo "-- 参考值：4:2:0 版本约 786 KB、JPEG 约 1.3 MB；数值明显不同说明重编码参数变了，需复核登录界面是否仍有绿条"
