#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); log=$ROOT/build/native.log
cd "$ROOT/engine" || exit 1
quiet='LoomTests|LoomGameTests|LoomGLTFTests|LoomAssetTests|LoomAudioPayloadTests|Loom3DPhysicsTests'
only=(--filter "^($quiet)\\." --skip 'OverdampedTimingTests')
[ -n "$1" ] && only=(--filter "$1")
[ -n "$LOOM_WINDOWS" ] && only=()
xcrun swift test "${only[@]}" --scratch-path "$ROOT/build/native" > "$log" 2>&1
code=$?
errors "$log" | head -40
count=$(awk "/^Test Suite '.*xctest' (passed|failed)/ { getline; for (at = 1; at < NF; at++) if (\$at == \"Executed\") sum += \$(at + 1) } END { print sum + 0 }" "$log")
[ "$count" -gt 0 ] || { verdict "failed: not a single test ran, see $log"; exit 1; }
[ $code = 0 ] && verdict "ok: $count native tests, $(( $(date +%s) - start )) s" || { grep -E "^.*error: -\[" "$log" | cut -c1-200 | sort -u | head -20; verdict "failed: $count native tests ran, see $log"; exit 1; }
