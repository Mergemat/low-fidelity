#!/bin/bash
# Local Mac build of a single plugin. CI packages every supported platform.
set -euo pipefail
cd "$(dirname "$0")/.."
plugin="${1:?Pass a plugin name and a new output directory}"
out="${2:?Pass a new output directory}"
case "$plugin" in
  C60|JustGrain|PitchPlease) ;;
  *) echo "Unknown plugin: $plugin" >&2; exit 1 ;;
esac
entry="$plugin/Sound.mud"
mud="${MUD_CLI:-mud}"
mkdir "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$mud" test "$entry" --quiet
"$mud" build "$entry" --target macos-universal --out "$work/$plugin"
for arch in arm64 x86_64; do
  "$mud" validate "$entry" --arch "$arch" --editor --out "$work/$plugin" --save "$work/$arch.json"
done
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$work/$plugin/$plugin.component/Contents/Info.plist")
cp LICENSE AGPL-3.0.txt "$work/$plugin/"
archive="$plugin-$version-macos-universal.zip"
ditto -c -k --keepParent "$work/$plugin" "$out/$archive"
(cd "$out" && unzip -tq "$archive" && shasum -a 256 "$archive" > SHA256SUMS)
