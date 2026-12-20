#!/bin/bash
# Build into a new directory. Never mix products from two commits.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:?Pass a new output directory}"
mkdir "$out"
out=$(cd "$out" && pwd)
mud="${MUD_CLI:-mud}"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
test "$(uname -m)" = arm64
for name in C60 JustGrain PitchPlease; do
  entry="$name/Sound.mud"
  package="$work/$name"
  mkdir "$package"
  "$mud" build "$entry" --out "$work/build-$name"
  "$mud" validate "$entry" --out "$work/build-$name" --save "$work/$name-validation.json"
  for ext in component vst3 app; do
    bundle="$name.$ext"
    ditto "$work/build-$name/$bundle" "$package/$bundle"
    codesign --verify --strict "$package/$bundle"
    lipo -verify_arch arm64 "$package/$bundle/Contents/MacOS/$name"
  done
  cp INSTALL.md LICENSE AGPL-3.0.txt "$package/"
  ditto -c -k --keepParent "$package" "$out/$name-macOS-arm64.zip"
  unzip -tq "$out/$name-macOS-arm64.zip"
done
(cd "$out" && shasum -a 256 *.zip > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
