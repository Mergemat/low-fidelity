#!/bin/bash
# Plan and verify one plugin release. Only the workflow publishes it.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sdk/versions.sh

fail() { echo "$*" >&2; exit 1; }
digest() { shasum -a 256 "$1" | awk '{print $1}'; }

plan() {
  tag=$1
  plugin=${tag%%-v*}
  case "$plugin" in
    PitchPlease) title='Pitch Please' ;;
    *) fail "Unknown plugin in $tag" ;;
  esac
  # Only a top-level version from the selected plugin's manifest can release it.
  version=$(awk '
    /^[[:space:]]*\[/ {exit}
    /^[[:space:]]*version[[:space:]]*=/ {
      if (++n != 1 || $0 !~ /^[[:space:]]*version[[:space:]]*=[[:space:]]*"[0-9.]+"[[:space:]]*(#.*)?$/) exit 1
      split($0, parts, "\""); print parts[2]
    }' "$plugin/mud.toml") || fail "Invalid version in $plugin/mud.toml"
  [[ $version =~ ^(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}$ ]] || fail "Invalid version in $plugin/mud.toml"
  [[ $tag == "$plugin-v$version" ]] || fail "Expected $plugin-v$version, got $tag"
}

check_product() {
  local target=$1 folder="artifacts/mud-products-$1" suffix=zip
  local module="$plugin/$plugin.vst3/Contents/Resources/moduleinfo.json"
  local names metadata file arch
  local files=(LICENSE AGPL-3.0.txt)
  case "$target" in
    macos-arm64)
      files+=("$plugin.component/Contents/MacOS/$plugin" "$plugin.app/Contents/MacOS/$plugin" "$plugin.vst3/Contents/MacOS/$plugin") ;;
    windows-x64)
      files+=("$plugin.exe" "$plugin.vst3/Contents/x86_64-win/$plugin.vst3") ;;
    linux-x64|linux-arm64)
      suffix=tar.gz
      arch=x86_64
      if [[ $target == linux-arm64 ]]; then arch=aarch64; fi
      files+=("$plugin" "$plugin.vst3/Contents/$arch-linux/$plugin.so") ;;
    *) fail "Unknown target $target" ;;
  esac
  local package="$folder/$plugin-$target.$suffix"
  [[ -s $package && -s $folder/$target.sha256 ]] || fail "Missing package or checksum for $target"
  [[ $(digest "$package") == "$(tr -d '[:space:]' < "$folder/$target.sha256")" ]] || fail "Checksum mismatch for $package"
  jq -e --arg plugin "$plugin" --arg target "$target" '
    .ok == true and (.message | startswith("validated ") and
      endswith($plugin + ".vst3 with " + (if $target == "linux-arm64" then "MUD VST3 probe" else "pluginval" end)))
  ' "$folder/validation.json" >/dev/null || fail "Missing native validation for $target"

  if [[ $suffix == zip ]]; then
    names=$(unzip -Z1 "$package") || fail "Cannot read $package"
    metadata=$(unzip -p "$package" "$module") || fail "Cannot read $package"
  else
    names=$(tar -tzf "$package") || fail "Cannot read $package"
    metadata=$(tar -xOzf "$package" "$module") || fail "Cannot read $package"
  fi
  for file in "${files[@]}"; do
    grep -Fxq "$plugin/$file" <<<"$names" || fail "Missing $file for $target"
  done
  if [[ $target == windows-x64 ]]; then
    local dll
    dll=$(grep -Ex "$plugin/mud_${plugin}_[A-Z][[:alnum:]]{3}\.dll" <<<"$names") || fail "Missing standalone DSP DLL"
    grep -Fxq "$plugin/$plugin.vst3/Contents/x86_64-win/${dll##*/}" <<<"$names" || fail "Missing VST3 DSP DLL"
  fi
  # JUCE moduleinfo allows trailing commas. Check every Version declaration.
  jq -Rse --arg v "$version" '[scan("\"Version\"\\s*:\\s*\"([^\"]*)\"")[]] | unique == [$v]' \
    <<<"$metadata" >/dev/null || fail "Incorrect VST3 version for $target"
  printf '%s\n' "$package"
}

assemble() {
  local target label package name pin url expected
  local targets=(macos-arm64 windows-x64 linux-x64 linux-arm64)
  local labels=('macOS · Apple Silicon' 'Windows x64' 'Linux x64' 'Linux ARM64')
  local notes='' i
  mkdir dist
  for i in "${!targets[@]}"; do
    target=${targets[i]}
    label=${labels[i]}
    package=$(check_product "$target")
    name=${package##*/}
    name="$plugin-$version-${name#"$plugin"-}"
    cp "$package" "dist/$name"
    notes+="${notes:+ · }[$label](https://github.com/Mergemat/low-fidelity/releases/download/$tag/$name)"
  done
  git archive --format=tar.gz --prefix="$plugin-$version/" -o "dist/$plugin-$version-source.tar.gz" HEAD -- "$plugin" scripts README.md LICENSE AGPL-3.0.txt
  git -C sdk archive --format=tar.gz --prefix=MUD/ -o "$PWD/dist/MUD-source.tar.gz" "$MUD_REV"
  git -C sdk archive --format=tar.gz --prefix=MUD-view/ -o "$PWD/dist/MUD-view-source.tar.gz" "$VIEW_REV"

  pin=$(sed -nE 's/^set\(rev ([0-9a-f]{40})\)$/\1/p' sdk/host/Bootstrap.cmake)
  expected=$(sed -n '/^fetch(JUCE /{n;p;}' sdk/host/Bootstrap.cmake | tr -d '[:space:]')
  [[ $pin =~ ^[0-9a-f]{40}$ && $expected =~ ^[0-9a-f]{64}$ ]] || fail "Missing JUCE pin"
  url="https://codeload.github.com/juce-framework/JUCE/tar.gz/$pin"
  curl -fsSL --retry 3 "$url" -o dist/JUCE-source.tar.gz
  [[ $(digest dist/JUCE-source.tar.gz) == "$expected" ]] || fail "JUCE checksum mismatch"
  (cd dist && LC_ALL=C shasum -a 256 *.tar.gz *.zip | LC_ALL=C sort -k2 > SHA256SUMS)
  printf '%s\n\n%s\n' "$notes" 'VST3 and standalone on all platforms. AU on macOS. Mac builds are ad hoc signed and unnotarized.' > notes.md
}

[[ $# == 2 ]] || fail "Usage: $0 plan|assemble PLUGIN-vVERSION"
plan "$2"
case "$1" in
  plan) printf 'plugin=%s\ntitle=%s %s\n' "$plugin" "$title" "$version" ;;
  assemble) assemble ;;
  *) fail "Expected plan or assemble" ;;
esac
