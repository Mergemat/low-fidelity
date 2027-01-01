#!/bin/bash
# Compatibility with the previous two-argument packaging command.
set -euo pipefail
export MUD_SOURCE=${1:?Pass the path to a MUD Git checkout}
exec "$(dirname "$0")/package.sh" PitchPlease "${2:?Pass a new output directory}"
