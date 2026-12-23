#!/bin/bash
# 让 Stats 3.1.4 在 Intel 平台显示 GPU 内存占用与历史（2026-12-26 修正版）
# 原理：Stats 读 PerformanceStatistics["In use system memory"]；
#       IntelAccelerator 实际发布的是 gartUsedBytes（GPU 已用 GART 内存，实时变化）。
# 关键点：该键名在 Swift 里是编译期字符串字面量，x86_64 编译为
#         movabsq $0xD000000000000014, %rdi   (0x14 = 20 = "In use system memory" 长度)
#         + leaq "In use system memory"(%rip) 的指针；
#         arm64 编译为 mov x0, #0x14 + movk x0, #0xd000, lsl #48。
#         因此只把 C 字符串换成 13 字节的 "gartUsedBytes" + 7 个 NUL 是无效的：
#         Swift 仍按 20 字节构造 String，得到 "gartUsedBytes\0\0\0\0\0\0\0"，查字典返回 nil → n/a。
#         必须同时把长度常量 0x14 改成 0x0d（13）。
# 本版同时修补 fat 二进制的 x86_64 与 arm64 两个切片，并同步两处长度常量。
# 注意：补丁需 ad-hoc 重签，会清掉原开发者 TeamIdentifier（RP2S87B72W）。
#       Stats 内置更新器校验 DMG 签名时要求「当前运行 app 的 Team ID」与 DMG 一致，
#       读不到就报 "DMG signature validation failed: could not read current team ID"，
#       因此本脚本同时把 update-interval 设为 Never 关闭内置更新器。
#       如需升级 Stats：重装官方 DMG → 重跑本脚本 → 再次关闭自动更新。
set -euo pipefail

APP="/Applications/Stats.app"
FW="$APP/Contents/Frameworks/GPU.framework/Versions/A/GPU"
BAK_DIR="$HOME/Library/Application Support/mibook-macos/stats-gpu-backup"
OLD="In use system memory"
NEW="gartUsedBytes"

mkdir -p "$BAK_DIR"
if [ ! -d "$BAK_DIR/GPU.framework.orig" ]; then
    cp -R "$APP/Contents/Frameworks/GPU.framework" "$BAK_DIR/GPU.framework.orig"
    echo "已备份原 GPU.framework -> $BAK_DIR/GPU.framework.orig"
fi

echo "退出 Stats..."
/usr/bin/killall -q Stats 2>/dev/null || true
sleep 1

cp "$BAK_DIR/GPU.framework.orig/Versions/A/GPU" "$FW"
chmod u+w "$FW"

python3 - "$FW" "$OLD" "$NEW" <<'PY'
import sys, struct
path, old, new = sys.argv[1], sys.argv[2].encode(), sys.argv[3].encode()
d = open(path, "rb").read()
oldz = old + b"\x00"
newz = new + b"\x00" * (len(oldz) - len(new))
assert len(newz) == len(oldz) == 21
assert struct.unpack(">I", d[:4])[0] == 0xcafebabe, "期望 universal fat 二进制"
nfat = struct.unpack(">I", d[4:8])[0]
out = bytearray(d)

# 两处长度常量所在的机器码上下文（含后续指令，保证唯一）
SIG_X86 = bytes.fromhex("48bf14000000000000d0488bb530fdff")   # movabs $0xD000000000000014,%rdi ; mov -0x2d0(%rbp),%rsi
SIG_X86_NEW = bytes.fromhex("48bf0d000000000000d0488bb530fdff") # 0x0d = 13
SIG_ARM = bytes.fromhex("684a40f9010141b2800280d20000faf2")   # ldr x8,[x19,#0x90]; orr x1,x8,#0x8000...; mov x0,#0x14; movk x0,#0xd000,lsl#48
SIG_ARM_NEW = bytes.fromhex("684a40f9010141b2a00180d20000faf2") # mov x0,#0x0d

for i in range(nfat):
    cputype, cpusub, off, size, align = struct.unpack(">IIIII", d[8 + i * 20:28 + i * 20])
    arch = {0x01000007: "x86_64", 0x0100000c: "arm64"}.get(cputype, hex(cputype))
    seg = d[off:off + size]
    pos = [j for j in range(len(seg) - len(oldz) + 1) if seg[j:j + len(oldz)] == oldz]
    assert len(pos) == 1, f"{arch}: 目标字符串匹配 {len(pos)} 次，中止"
    s = pos[0]
    out[off + s:off + s + len(oldz)] = newz
    print(f"{arch}: 字符串 offset={off + s} '{old.decode()}' -> '{new.decode()}'")

    sig, sig_new = (SIG_X86, SIG_X86_NEW) if cputype == 0x01000007 else (SIG_ARM, SIG_ARM_NEW)
    hits = [j for j in range(len(seg) - len(sig) + 1) if seg[j:j + len(sig)] == sig]
    assert len(hits) == 1, f"{arch}: 长度常量特征码匹配 {len(hits)} 次，中止"
    h = hits[0]
    out[off + h:off + h + len(sig)] = sig_new
    print(f"{arch}: 字面量长度 offset={off + h} 0x14 (20) -> 0x0d (13)")

open(path, "wb").write(bytes(out))
PY

echo "重新签名 GPU.framework (ad-hoc)..."
/usr/bin/codesign --force --sign - "$APP/Contents/Frameworks/GPU.framework/Versions/A" 2>&1

echo "关闭 Stats 内置更新检查（ad-hoc 签名无 Team ID，无法校验更新 DMG）..."
/usr/bin/defaults write eu.exelban.Stats update-interval -string "Never"

echo "启动 Stats..."
/usr/bin/open -a "$APP"
sleep 3
echo "=== 进程 ==="
pgrep -fl "/Applications/Stats.app/Contents/MacOS/Stats" || echo "Stats 未运行"
echo "=== 签名 ==="
/usr/bin/codesign -dv --verbose=2 "$APP/Contents/Frameworks/GPU.framework/Versions/A" 2>&1 | grep -E "Signature|Identifier|TeamIdentifier" | head -6
echo "=== 实时 GPU 内存（应被 Stats 读取） ==="
ioreg -lw0 -r -c IntelAccelerator 2>/dev/null | grep -oE '"gartUsedBytes"=[^,}]*' | head -1
