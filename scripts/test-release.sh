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
for plugin in C60 JustGrain PitchPlease; do
  version=$(awk -F'"' '/^version = / {print $2}' "$plugin/mud.toml")
  bash scripts/release.sh plan "$plugin-v$version" | grep -Fx "plugin=$plugin"
  reject 'Expected' bash scripts/release.sh plan "$plugin-v$version.1"
done
for tag in v0.1.2 Spectrum-v0.1.2 Grains-v0.1.2 ../C60-v0.1.2; do
  reject 'Unknown plugin' bash scripts/release.sh plan "$tag"
done

mkdir -p "$work"/{scripts,C60,sdk/src,bin}
cp scripts/release.sh "$work/scripts/"
cd "$work"
printf 'version = "1.2.3"\n' > C60/mud.toml
touch LICENSE AGPL-3.0.txt
printf 'SDK archive fixture' > juce
cat > sdk/src/toolchain.rs <<EOF
const JUCE: Archive = Archive {
    url: "https://codeload.github.com/juce-framework/JUCE/tar.gz/0123456789abcdef0123456789abcdef01234567",
    digest: "$(shasum -a 256 juce | awk '{print $1}')",
};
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
  if [[ $repo == . ]]; then git add C60 LICENSE AGPL-3.0.txt; else git -C sdk add src; fi
  git -C "$repo" -c user.name=Fixture -c user.email=test@example.invalid -c commit.gpgSign=false commit -qm fixture
done

package() {
  local target=$1 folder="$PWD/artifacts/mud-products-$1"
  local contents=C60/C60.vst3/Contents
  mkdir -p "$folder" "$contents/Resources"
  cp LICENSE AGPL-3.0.txt C60/
  printf '{"Version":"%s",}' "${2:-1.2.3}" > "$contents/Resources/moduleinfo.json"
  printf '[{"ok":true,"name":"C60","reference":true}]' > "$folder/validation.json"
  case "$target" in
    macos-universal)
      for ext in vst3 component app; do
        mkdir -p "C60/C60.$ext/Contents/MacOS"
        touch "C60/C60.$ext/Contents/MacOS/C60"
      done
      printf '[{"ok":true,"reference":true,"name":"C60","architecture":"arm64"},{"ok":true,"reference":true,"name":"C60","architecture":"x86_64"}]' > "$folder/validation.json" ;;
    windows-x64)
      mkdir -p "$contents/x86_64-win"
      touch C60/C60.exe "$contents/x86_64-win/C60.vst3" ;;
    linux-*)
      local arch=x86_64
      if [[ $target == linux-arm64 ]]; then arch=aarch64; fi
      mkdir -p "$contents/$arch-linux"
      touch C60/C60 "$contents/$arch-linux/C60.so" ;;
  esac
  if [[ $target == linux-* ]]; then
    tar -czf "$folder/C60-$target.tar.gz" C60
  else
    zip -qr "$folder/C60-$target.zip" C60
  fi
  shasum -a 256 "$folder/C60-$target".* | awk '{print $1}' > "$folder/$target.sha256"
}

for target in macos-universal windows-x64 linux-x64 linux-arm64; do package "$target"; done
bash scripts/release.sh assemble C60-v1.2.3
(cd dist && shasum -a 256 -c SHA256SUMS)
[[ $(wc -l < dist/SHA256SUMS) -eq 7 ]]
grep -Fq 'C60-1.2.3-windows-x64.zip' notes.md
rm -rf dist
package windows-x64 1.2.4
reject 'Incorrect VST3 version' bash scripts/release.sh assemble C60-v1.2.3
rm -rf dist
echo broken > artifacts/mud-products-windows-x64/C60-windows-x64.zip
reject 'Checksum mismatch' bash scripts/release.sh assemble C60-v1.2.3
rm -rf dist
echo '[]' > artifacts/mud-products-macos-universal/validation.json
reject 'Missing native validation' bash scripts/release.sh assemble C60-v1.2.3
