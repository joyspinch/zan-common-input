#!/usr/bin/env bash
# 无头测试：./tests/run.sh   （PAD_KIT=1 时额外编译 Kit 适配层，需要 ../kit 存在）
set -euo pipefail
cd "$(dirname "$0")/.."
ZAN_HOME="${ZAN_HOME:-$HOME/Desktop/zan-lang}"
mkdir -p build
rm -f build/pad_test build/kit_compile
"$ZAN_HOME/build/zanc" tests/pad_test.zan src --auto-stdlib --package-project "$ZAN_HOME" -o build/pad_test 2>&1 \
  | grep -v -E "debug info with an invalid version|duplicate libraries|nounwind|^Optimization report|^  (Escape|ARC|DCE|Devirt):|^Compiled" || true
test -x build/pad_test
./build/pad_test

# Kit 适配层：只做编译 + 启动检查
if [ -d ../kit ]; then
  "$ZAN_HOME/build/zanc" tests/kitcheck/kit_compile.zan src kit ../kit --auto-stdlib --package-project "$ZAN_HOME" -o build/kit_compile 2>&1 \
    | grep -v -E "debug info with an invalid version|duplicate libraries|nounwind|^Optimization report|^  (Escape|ARC|DCE|Devirt):|^Compiled" || true
  test -x build/kit_compile
  ./build/kit_compile
fi
