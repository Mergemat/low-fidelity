#!/bin/bash
# Exercise the complete tag workflow with local archives and no network access.
set -euo pipefail
cd "$(dirname "$0")/.."
reject() {
  local reason=$1
  shift
  if "$@" >"$work/log" 2>&1; then
    echo "Unexpected success: $*" >&2
    exit 1
  fi
  grep -Fq "$reason" "$work/log" || { cat "$work/log" >&2; exit 1; }
}

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
plugin=PitchPlease
version=$(awk -F'"' '/^version = / {print $2}' "$plugin/mud.toml")
bash scripts/release.sh plan "$plugin-v$version" | grep -Fx "plugin=$plugin"
reject 'Expected' bash scripts/release.sh plan "$plugin-v$version.1"
for tag in v0.1.2 Other-v0.1.2 ../PitchPlease-v0.1.2; do
  reject 'Unknown plugin' bash scripts/release.sh plan "$tag"
done

mkdir -p "$work"/{scripts/sdk,PitchPlease,sdk/host,bin}
cp scripts/release.sh "$work/scripts/"
cd "$work"
printf "MUD_REV=HEAD\nVIEW_REV=HEAD\n" > scripts/sdk/versions.sh
printf 'version = "1.2.3"\n' > PitchPlease/mud.toml
touch README.md LICENSE AGPL-3.0.txt
printf 'SDK archive fixture' > juce
cat > sdk/host/Bootstrap.cmake <<EOF
set(rev 0123456789abcdef0123456789abcdef01234567)
fetch(JUCE "fixture"
    $(shasum -a 256 juce | awk '{print $1}')
    "fixture" CMakeLists.txt)
EOF
cat > bin/curl <<'EOF'
#!/bin/bash
set -eu
[[ $4 == https://codeload.github.com/juce-framework/JUCE/tar.gz/0123456789abcdef0123456789abcdef01234567 && $5 == -o ]]
cp juce "$6"
EOF
chmod +x bin/curl
export PATH="$PWD/bin:$PATH"
for repo in . sdk; do
  git -C "$repo" init -q
  if [[ $repo == . ]]; then git add PitchPlease scripts README.md LICENSE AGPL-3.0.txt; else git -C sdk add host; fi
  git -C "$repo" -c user.name=Fixture -c user.email=test@example.invalid -c commit.gpgSign=false commit -qm fixture
done

package() {
  local target=$1 folder="$PWD/artifacts/mud-products-$1"
  local contents=PitchPlease/PitchPlease.vst3/Contents
  mkdir -p "$folder" "$contents/Resources"
  cp LICENSE AGPL-3.0.txt PitchPlease/
  printf '{"Version":"%s",}' "${2:-1.2.3}" > "$contents/Resources/moduleinfo.json"
  local validator=pluginval
  if [[ $target == linux-arm64 ]]; then validator="MUD VST3 probe"; fi
  printf '{"ok":true,"message":"validated /tmp/PitchPlease.vst3 with %s"}' "$validator" > "$folder/validation.json"
  case "$target" in
    macos-arm64)
      for ext in vst3 component app; do
        mkdir -p "PitchPlease/PitchPlease.$ext/Contents/MacOS"
        touch "PitchPlease/PitchPlease.$ext/Contents/MacOS/PitchPlease"
      done ;;
    windows-x64)
      mkdir -p "$contents/x86_64-win"
      touch PitchPlease/PitchPlease.exe "$contents/x86_64-win/PitchPlease.vst3"
      touch PitchPlease/mud_PitchPlease_Crp7.dll "$contents/x86_64-win/mud_PitchPlease_Crp7.dll" ;;
    linux-*)
      local arch=x86_64
      if [[ $target == linux-arm64 ]]; then arch=aarch64; fi
      mkdir -p "$contents/$arch-linux"
      touch PitchPlease/PitchPlease "$contents/$arch-linux/PitchPlease.so" ;;
  esac
  if [[ $target == linux-* ]]; then
    tar -czf "$folder/PitchPlease-$target.tar.gz" PitchPlease
  else
    zip -qr "$folder/PitchPlease-$target.zip" PitchPlease
  fi
  shasum -a 256 "$folder/PitchPlease-$target".* | awk '{print $1}' > "$folder/$target.sha256"
}

for target in macos-arm64 windows-x64 linux-x64 linux-arm64; do package "$target"; done
bash scripts/release.sh assemble PitchPlease-v1.2.3
(cd dist && shasum -a 256 -c SHA256SUMS)
[[ $(wc -l < dist/SHA256SUMS) -eq 8 ]]
grep -Fq 'PitchPlease-1.2.3-windows-x64.zip' notes.md
rm -rf dist
package windows-x64 1.2.4
reject 'Incorrect VST3 version' bash scripts/release.sh assemble PitchPlease-v1.2.3
rm -rf dist
echo broken > artifacts/mud-products-windows-x64/PitchPlease-windows-x64.zip
reject 'Checksum mismatch' bash scripts/release.sh assemble PitchPlease-v1.2.3
rm -rf dist
echo '[]' > artifacts/mud-products-macos-arm64/validation.json
reject 'Missing native validation' bash scripts/release.sh assemble PitchPlease-v1.2.3
