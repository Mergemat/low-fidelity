#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
args=(--rate 48000 --block 64 --automate --iterations "${ITERATIONS:-5000}")
scripts/mud bench PitchPlease "${args[@]}"
