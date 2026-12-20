#!/usr/bin/env bash
# 交叉编译检查：核心库 + 无头测试能否编到 win-x64 / linux-x64 / linux-arm64（只编不跑）。
set -uo pipefail
cd "$(dirname "$0")/.."
ZAN_HOME="${ZAN_HOME:-$(cd "$(dirname "$0")" && while [ "$PWD" != "/" ] && [ ! -d "$PWD/zan-lang" ]; do cd ..; done; [ -d "$PWD/zan-lang" ] && echo "$PWD/zan-lang" || echo "$HOME/Desktop/zan-lang")}"
ZAN_PACKAGES_DIR="${ZAN_PACKAGES_DIR:-$(dirname "$ZAN_HOME")/zan-packages-split}"
ZAN_PKG_ARGS=()
[ -d "$ZAN_PACKAGES_DIR" ] && ZAN_PKG_ARGS=(--pkg-dir "$ZAN_PACKAGES_DIR")
mkdir -p build
rc=0
for T in win-x64 linux-x64 linux-arm64 macos-x64; do
  OUT="build/pad_test_$T"; [ "$T" = win-x64 ] && OUT="$OUT.exe"
  rm -f "$OUT"
  LP=""; [ "$T" = macos-x64 ] && LP="$(xcrun --show-sdk-path 2>/dev/null)/usr/lib"
  ZAN_LIB_PATH="${ZAN_LIB_PATH:-$LP}" "$ZAN_HOME/build/zanc" tests/pad_test.zan src --auto-stdlib --package-project "$ZAN_HOME" "${ZAN_PKG_ARGS[@]}" --target "$T" -o "$OUT" 2>&1 | grep -E "error" | head -5
  if [ -f "$OUT" ]; then echo "cross $T OK  ($(file -b "$OUT" | cut -c1-60))"; else echo "cross $T FAILED"; rc=1; fi
done
exit $rc
