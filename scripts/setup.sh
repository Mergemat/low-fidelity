#!/bin/bash
# Prepare a private SDK from pinned sources. Never patch the source checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/sdk/env.sh
if [[ -x $MUD_CLI && -f $MUD_ROOT/.version && $(cat "$MUD_ROOT/.version") == "$fingerprint" ]]; then
  exit 0
fi
if [[ -e $MUD_ROOT && ! -f $MUD_ROOT/.version ]]; then
  echo "Refusing to replace an unmanaged SDK in $MUD_ROOT. Set LF_BUILD to a dedicated cache." >&2
  exit 1
fi
src=${MUD_SOURCE:-../mud}
if ! git -C "$src" cat-file -e "$MUD_REV^{commit}" 2>/dev/null ||
   ! git -C "$src" cat-file -e "$VIEW_REV^{commit}" 2>/dev/null; then
  echo "Set MUD_SOURCE to a full checkout of Mergemat/mud containing $MUD_REV and $VIEW_REV" >&2
  exit 1
fi
mkdir -p "$LF_BUILD"
stage=$(mktemp -d "$LF_BUILD/setup.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
git -C "$src" archive "$MUD_REV" app pkg host workspace.blood LICENSE | tar -xf - -C "$stage"
for patch in scripts/sdk/fixes.patch scripts/sdk/mud.patch; do
  (cd "$stage" && GIT_CEILING_DIRECTORIES="$(dirname "$stage")" git apply -) < "$patch"
done
mkdir "$stage/native"
git -C "$src" archive "$VIEW_REV" src/compiler/{inputs,notes,pitch,voices}.inc |
  tar -xf - -C "$stage/native" --strip-components=2
cp scripts/sdk/Readers.* "$stage/native/"
(cd "$stage" && "$BLOOD_BIN" build mud.main --opt 3 -o "mud$ext")

# MUD 0.6 is used only for the original native editor.
view=${MUD_VIEW_CLI:-$home/versions/0.6.0/bin/mud$ext}
if [[ ! -x $view ]]; then
  legacy="$LF_BUILD/view-$VIEW_REV"
  view="$legacy/target/release/mud$ext"
  if [[ ! -x $view ]]; then
    mkdir -p "$legacy"
    git -C "$src" archive "$VIEW_REV" | tar -xf - -C "$legacy"
    (cd "$legacy" && cargo build --release --locked --bin mud)
  fi
fi
node scripts/sdk/editor.mjs PitchPlease "$LF_BUILD" "$view"
printf '%s\n' "$fingerprint" > "$stage/.version"
if [[ -d $MUD_ROOT ]]; then mv "$MUD_ROOT" "$LF_BUILD/old-$$"; fi
mv "$stage" "$MUD_ROOT"
if [[ -d $LF_BUILD/old-$$ ]]; then rm -rf "$LF_BUILD/old-$$"; fi
