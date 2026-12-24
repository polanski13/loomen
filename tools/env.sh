ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
VERSION=6.4.4
HOME_SWIFT=${LOOM_WEB_SWIFT:-$ROOT/.toolchain}
SWIFT=$HOME_SWIFT/usr/bin/swift
SDKS=$HOME_SWIFT/sdks
SDK=swift-$VERSION-RELEASE_wasm
wasm_swift() { PATH=$HOME_SWIFT/usr/bin:$PATH "$SWIFT" "$1" --swift-sdks-path "$SDKS" --swift-sdk "$SDK" "${@:2}"; }
errors() { sed -E 's/\x1b\[[0-9;]*m//g' "$1" | grep -E 'error: ' | grep -vE 'SwiftCompile|EmitSwiftModule|`-' | sort -u; }
verdict() { echo "VERDICT $1"; }
BINARYEN=version_134.a
BINARYEN_SUM=59b85a599916ea2956cf2cd83d7daf26911b3aa695c2102bb1daf39b818d732c
OPTIMIZER=$ROOT/build/binaryen/binaryen-$BINARYEN/bin/wasm-opt
FEATURES="--enable-bulk-memory --enable-sign-ext --enable-mutable-globals --enable-nontrapping-float-to-int --enable-reference-types --enable-multivalue --enable-simd"
mkdir -p "$ROOT/build"
