#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); log=$ROOT/build/desktop.log
cd "$ROOT/engine/Devkit/desktop" || exit 1
LOOM_RECORD=1 xcrun swift test ${1:+--filter "$1"} --scratch-path "$ROOT/build/record-test" > "$log" 2>&1
code=$?
errors "$log" | head -40
grep -E "Executed [0-9]+ tests" "$log" | tail -1
[ $code = 0 ] && verdict "ok: renderer tests, $(( $(date +%s) - start )) s" || { verdict "failed: renderer tests, see $log"; exit 1; }
