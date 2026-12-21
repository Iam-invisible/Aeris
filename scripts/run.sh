#!/usr/bin/env bash
# Builds (Debug) and launches Aeris.
set -euo pipefail
cd "$(dirname "$0")/.."
if pgrep -x Aeris >/dev/null; then
  echo "Quit Aeris first. The development build shares its profile." >&2
  exit 1
fi
scripts/build.sh Debug
WORK="$(mktemp -d -t aeris-run)"
trap 'scripts/unregister-temp.sh "$WORK/Aeris.app"; rm -rf "$WORK"' EXIT
ditto -x -k build/Aeris-Debug.zip "$WORK"
"$WORK/Aeris.app/Contents/MacOS/Aeris" "$@"
