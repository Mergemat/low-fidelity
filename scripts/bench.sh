#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/setup.sh
source scripts/sdk/env.sh
args=(--rate 48000 --block 64 --automate --iterations "${ITERATIONS:-5000}")
"$MUD_CLI" bench PitchPlease/Sound.mud "${args[@]}"
