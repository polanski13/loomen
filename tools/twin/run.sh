#!/bin/bash
source "$(dirname "$0")/../env.sh"
start=$(date +%s); here=$ROOT/tools/twin; work=$ROOT/build/twin; mkdir -p "$work"
[ "$work/mac" -nt "$here/Sources/Twin/main.swift" ] || xcrun swiftc -O "$here/Sources/Twin/main.swift" -o "$work/mac" 2> "$work/mac.log" || { verdict "failed: the Mac program does not compile, see $work/mac.log"; exit 1; }
cd "$here" || exit 1
LOOM_PLAYER=1 wasm_swift build -c release --scratch-path "$work/out" > "$work/log" 2>&1 || { errors "$work/log" | head -20 | cut -c1-200; verdict "failed: the web program does not compile, see $work/log"; exit 1; }
cd "$work" || exit 1; export TZ=UTC
./mac > mac.txt
node --no-warnings --stack-size=3900 "$ROOT/tools/light.mjs" "$(find out -name Twin.wasm -not -path '*Intermediates*' | head -1)" > ours.txt 2> ours.err || { grep -m1 -iE 'error|fatal' ours.err | cut -c1-200; tail -1 ours.txt | cut -c1-200; }
node "$here/compare.mjs" mac.txt ours.txt "${1:-3}"
code=$?; echo "$(( $(date +%s) - start )) s"; exit $code
