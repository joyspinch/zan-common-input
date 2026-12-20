#!/usr/bin/env bash
# 编译并运行实机探针：./tools/probe.sh   （需要 ../kit）
set -euo pipefail
cd "$(dirname "$0")/.."
ZAN_HOME="${ZAN_HOME:-$(cd "$(dirname "$0")" && while [ "$PWD" != "/" ] && [ ! -d "$PWD/zan-lang" ]; do cd ..; done; [ -d "$PWD/zan-lang" ] && echo "$PWD/zan-lang" || echo "$HOME/Desktop/zan-lang")}"
ZAN_PACKAGES_DIR="${ZAN_PACKAGES_DIR:-$(dirname "$ZAN_HOME")/zan-packages-split}"
ZAN_PKG_ARGS=()
[ -d "$ZAN_PACKAGES_DIR" ] && ZAN_PKG_ARGS=(--pkg-dir "$ZAN_PACKAGES_DIR")
mkdir -p build
rm -f build/padprobe
"$ZAN_HOME/build/zanc" tools/padprobe.zan src kit ../kit ../platform/src --auto-stdlib --package-project "$ZAN_HOME" "${ZAN_PKG_ARGS[@]}" "$@" -o build/padprobe 2>&1 \
  | grep -v -E "debug info with an invalid version|duplicate libraries|nounwind|^Optimization report|^  (Escape|ARC|DCE|Devirt):|^Compiled" || true
test -x build/padprobe
if [ "${PAD_PROBE_BUILD_ONLY:-}" = "1" ]; then exit 0; fi
./build/padprobe
