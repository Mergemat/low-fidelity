#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
scripts/mud check PitchPlease
scripts/mud lint PitchPlease
test -s PitchPlease/plugin.test.json
scripts/mud test PitchPlease
