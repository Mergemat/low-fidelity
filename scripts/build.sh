#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
plugin=${1:?Pass a plugin name}
case "$plugin" in
  PitchPlease) ;;
  *) echo "Unknown plugin: $plugin" >&2; exit 1 ;;
esac
scripts/mud build "$plugin" --out "${2:-dist}" --jobs "${CMAKE_BUILD_PARALLEL_LEVEL:-6}"
