#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
plugin=${1:?Pass a plugin name}
case "$plugin" in
  PitchPlease) ;;
  *) echo "Unknown plugin: $plugin" >&2; exit 1 ;;
esac
scripts/setup.sh
source scripts/sdk/env.sh
if [[ ! -d $MUD_TOOLS_DIR/JUCE ]]; then "$MUD_CLI" bootstrap --tools "$MUD_TOOLS_DIR"; fi
entry="$plugin/Sound.mud"
work="$LF_BUILD/native/$plugin"
"$MUD_CLI" portable "$entry" --out "$work"
if [[ -f $plugin/View.mudx ]]; then
  node scripts/sdk/product.mjs "$plugin" "$work/generated"
fi
generator=(-G Ninja)
if [[ ${OS:-} == Windows_NT ]]; then generator=(); fi
cmake -S "$MUD_ROOT/host" -B "$work" "${generator[@]}" -DCMAKE_BUILD_TYPE=Release \
  -DMUD_JUCE="${MUD_JUCE_DIR:-$MUD_TOOLS_DIR/JUCE}" -DMUD_TOOLS="$MUD_TOOLS_DIR"
cmake --build "$work" --config Release --parallel "${CMAKE_BUILD_PARALLEL_LEVEL:-6}"
cmake --install "$work" --config Release --prefix "${2:-dist}"
