#!/bin/bash
source "$(dirname "$0")/env.sh"
start=$(date +%s); tag=swift-$VERSION-RELEASE; site=https://download.swift.org/swift-$VERSION-release
fail() { verdict "failed: $1"; exit 1; }
optimizer() {
  [ -x "$OPTIMIZER" ] && return
  local name=binaryen-$BINARYEN-arm64-macos.tar.gz folder=$ROOT/build/binaryen
  mkdir -p "$folder/download"
  curl -fsSL --retry 3 -o "$folder/download/$name" "https://github.com/WebAssembly/binaryen/releases/download/$BINARYEN/$name" || fail "wasm-opt download"
  [ "$(shasum -a 256 "$folder/download/$name" | cut -d' ' -f1)" = "$BINARYEN_SUM" ] || fail "wasm-opt checksum"
  tar -xzf "$folder/download/$name" -C "$folder" || fail "unpacking wasm-opt"
}
optimizer
if [ -x "$SWIFT" ] && [ -d "$SDKS/${tag}_wasm.artifactbundle" ]; then verdict "ok: Swift $VERSION is already here"; exit 0; fi
[ -e "$HOME_SWIFT" ] && fail "$HOME_SWIFT exists but is incomplete, remove it first"
work=$(mktemp -d) || fail "no temporary folder"
trap 'rm -r "$work"' EXIT
curl -fsSL --retry 3 -o "$work/sdk.tar.gz" "$site/wasm-sdk/$tag/${tag}_wasm.artifactbundle.tar.gz" || fail "SDK download"
curl -fsSL --retry 3 -o "$work/swift.pkg" "$site/xcode/$tag/$tag-osx.pkg" || fail "toolchain download"
want=$(curl -fsSL https://www.swift.org/api/v1/install/releases.json | node -e '
  const releases = JSON.parse(require("fs").readFileSync(0));
  console.log(releases.find(r => r.tag === process.argv[1])?.platforms.find(p => p.platform === "wasm-sdk")?.checksum ?? "");' "$tag")
got=$(shasum -a 256 "$work/sdk.tar.gz" | cut -d' ' -f1)
[ -n "$want" ] && [ "$want" = "$got" ] || fail "SDK checksum, expected '$want', got '$got'"
pkgutil --check-signature "$work/swift.pkg" | grep -q 'Developer ID Installer: Swift Open Source (V9AUD2URP3)' || fail "toolchain signature"
pkgutil --expand-full "$work/swift.pkg" "$work/package" || fail "unpacking the toolchain"
mkdir -p "$HOME_SWIFT/sdks"
mv "$work/package/$tag-osx-package.pkg/Payload/usr" "$HOME_SWIFT/usr" || fail "installing the toolchain"
tar -xzf "$work/sdk.tar.gz" -C "$SDKS" || fail "unpacking the SDK"
"$SWIFT" --version 2>&1 | grep -q "$VERSION" || fail "Swift does not start"
verdict "ok: Swift $VERSION in $HOME_SWIFT, $(( $(date +%s) - start )) s"
