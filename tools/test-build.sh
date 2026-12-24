#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); log=$ROOT/build/tests.log
cd "$ROOT/engine" || exit 1
LOOM_WEB=1 LOOM_PORTABLE=1 wasm_swift build --build-tests -c debug --scratch-path "$ROOT/build/tests" -Xlinker -z -Xlinker stack-size=16777216 -Xlinker --stack-first -Xlinker --global-base=16777216 "$@" > "$log" 2>&1 || { errors "$log" | head -60; verdict "failed: tests do not build, see $log"; exit 1; }
find "$ROOT/build/tests" -name '*.wasm' -not -path '*/Intermediates*' | xargs ls -la
verdict "ok: tests built, $(( $(date +%s) - start )) s"
