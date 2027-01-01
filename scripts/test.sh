#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/setup.sh
source scripts/sdk/env.sh
"$MUD_CLI" check PitchPlease/Sound.mud
test -s PitchPlease/Sound.test.json
"$MUD_CLI" test PitchPlease/Sound.mud
