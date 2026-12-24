#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); name=LoomWeb; [ -n "$LOOM_RECORD" ] && name=LoomRecord
log=$ROOT/build/$name.log; out=$ROOT/build/player-$name
cd "$ROOT/engine/Devkit/desktop" || exit 1
LOOM_PLAYER=1 wasm_swift build -c release --scratch-path "$out" --product $name > "$log" 2>&1 || { errors "$log" | head -40; verdict "failed: build, see $log"; exit 1; }
made=$(find "$out" -name $name.wasm -not -path '*/Intermediates*' | head -1)
trimmed=$ROOT/build/$name.trimmed.wasm
node "$ROOT/tools/trim.mjs" "$made" "$trimmed" "$ROOT/tools/cut.txt" >> "$log" 2>&1 || { tail -1 "$log"; exit 1; }
"$OPTIMIZER" "$trimmed" $FEATURES -O3 --one-caller-inline-max-function-size=60 --strip-debug --strip-producers -o "$ROOT/build/$name.wasm" 2>> "$log" || { verdict "failed: wasm-opt, see $log"; exit 1; }
verdict "ok: $name.wasm, $(( $(date +%s) - start )) s"
