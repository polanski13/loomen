#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); out=$ROOT/build/record; log=$ROOT/build/record.log; pack=$ROOT/build/pack
mkdir -p "$out"
cd "$ROOT/engine/Devkit/desktop" || exit 1
LOOM_RECORD=1 xcrun swift build -c release --scratch-path "$out" --product LoomRecord > "$log" 2>&1 || { errors "$log" | head; verdict "failed: the compiler of screens did not build, see $log"; exit 1; }
made=$(find "$out" -type f -name LoomRecord -perm +111 | grep -v dSYM | head -1)
rm -rf "$pack"
"$made" --pack "$pack" "$ROOT"/demo/screens/*.loom 2> "$ROOT/build/pack.err" || { grep -o 'Error raised at top level: .*' "$ROOT/build/pack.err" | cut -c28-; verdict "failed: a screen did not compile"; exit 1; }
verdict "ok: $(ls "$pack/fixtures" | wc -l | tr -d ' ') screens packed, $(( $(date +%s) - start )) s"
