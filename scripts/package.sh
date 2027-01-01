#!/bin/bash
# Validate and package the host architecture. CI passes the expected target.
set -euo pipefail
cd "$(dirname "$0")/.."
plugin=${1:?Pass a plugin name and a new output directory}
out=${2:?Pass a new output directory}
case "$plugin" in
  PitchPlease) ;;
  *) echo "Unknown plugin: $plugin" >&2; exit 1 ;;
esac
case "$(uname -s)-$(uname -m)" in
  Darwin-arm64) target=macos-arm64 ;;
  Linux-x86_64) target=linux-x64 ;;
  Linux-aarch64) target=linux-arm64 ;;
  MINGW*-x86_64|MSYS*-x86_64) target=windows-x64 ;;
  *) echo 'Unsupported MUD target' >&2; exit 1 ;;
esac
[[ $target == "${3:-$target}" ]] || { echo "Unexpected target $target" >&2; exit 1; }
mkdir "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
scripts/mud check "$plugin"
scripts/mud lint "$plugin"
scripts/mud test "$plugin"
scripts/mud build "$plugin" --out "$work/$plugin" --jobs "${CMAKE_BUILD_PARALLEL_LEVEL:-6}" --validate --json > "$out/validation.json"
cp LICENSE AGPL-3.0.txt "$work/$plugin/"
archive="$plugin-$target.zip"
case "$target" in
  macos-*)
    for ext in vst3 app component; do
      codesign --verify --strict "$work/$plugin/$plugin.$ext"
    done
    ditto -c -k --keepParent "$work/$plugin" "$out/$archive"
    unzip -tq "$out/$archive" ;;
  windows-*)
    (cd "$work" && 7z a -tzip "$out/$archive" "$plugin" && 7z t "$out/$archive") ;;
  linux-*)
    archive="$plugin-$target.tar.gz"
    tar -czf "$out/$archive" -C "$work" "$plugin" ;;
esac
(cd "$out" && {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$archive"
  else
    shasum -a 256 "$archive"
  fi
} | awk '{print $1}' > "$target.sha256")
