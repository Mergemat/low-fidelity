#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
for project in */Sound.mud; do
  echo "Testing ${project%/*}"
  test -s "${project%.mud}.test.json"
  "${MUD_CLI:-mud}" test "$project" --quiet
done
