#!/bin/bash
# Build the shared stereo variant without changing the installed MUD or a checkout.
set -euo pipefail
cd "$(dirname "$0")/.."
repo="${1:?Pass the path to a MUD Git checkout and a new output directory}"
out="${2:?Pass a new output directory}"
ref=09c9487eb8db9603f8f83835f1ac4948bfcc24e1  # MUD v0.3.5
checks="$PWD/verification/PitchPlease/optimized"
if [[ -e "$out" ]]; then
  echo "Output already exists: $out" >&2
  exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/mud"
git -C "$repo" archive "$ref" | tar -xf - -C "$work/mud"
export CARGO_TARGET_DIR="$work/target"
export MUD_CLI="$CARGO_TARGET_DIR/release/mud"
entry=PitchPlease/Sound.mud
# The normal compiler must remain usable for source builds and regression tests.
mud portable "$entry" --out "$work/stock"
(
  cd "$work/mud"
  patch -p1 < "$checks/mud-0.3.5.patch"
  cargo test --locked --lib pitch_path_must_be_stereo_symmetric
  cargo test --locked --lib nearest_note_respects_octave_boundaries_and_empty_masks
  cargo build --release --locked --bin mud
)
"$MUD_CLI" portable "$entry" --out "$work/optimized"
grep -q 'Shared stereo pitch path' "$work/optimized/generated/kernel.hpp" || {
  echo "This source no longer qualifies for shared stereo processing" >&2
  exit 1
}
"${CXX:-clang++}" -std=c++17 -O3 -ffp-model=strict \
  -I"$work" "$checks/equivalence.cpp" -o "$work/equivalence"
"$work/equivalence"
"${CXX:-clang++}" -std=c++17 -O3 -fno-math-errno -fno-trapping-math -ffp-contract=on \
  -DCHECK_NATIVE_ROUNDING -I"$work" "$checks/equivalence.cpp" -o "$work/native-rounding"
"$work/native-rounding"
scripts/package.sh PitchPlease "$out"
