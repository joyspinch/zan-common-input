#!/usr/bin/env bash
# 编译并运行实机探针：./tools/probe.sh   （需要 ../kit）
set -euo pipefail
cd "$(dirname "$0")/.."
ZAN_HOME="${ZAN_HOME:-$HOME/Desktop/zan-lang}"
mkdir -p build
rm -f build/padprobe
"$ZAN_HOME/build/zanc" tools/padprobe.zan src kit ../kit --auto-stdlib --package-project "$ZAN_HOME" "$@" -o build/padprobe 2>&1 \
  | grep -v -E "debug info with an invalid version|duplicate libraries|nounwind|^Optimization report|^  (Escape|ARC|DCE|Devirt):|^Compiled" || true
test -x build/padprobe
if [ "${PAD_PROBE_BUILD_ONLY:-}" = "1" ]; then exit 0; fi
./build/padprobe
