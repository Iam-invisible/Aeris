#!/usr/bin/env bash
# Wrap a signed, movie-free Aeris.app for drag-and-drop. Sign the wrapper with the
# same identity. In distribution builds staple the input first and the output next.
# Usage: SIGN_IDENTITY=... scripts/pack-first-run-app.sh <Aeris.app> <new/Aeris.app>
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?Pass the signed, movie-free Aeris.app}"
DEST="${2:?Pass a new destination for Aeris.app}"
FILM="$ROOT/App/FirstRun/Meadow.mp4"
if [[ ! -f "$APP/Contents/MacOS/Aeris" || -e "$APP/Contents/Resources/Meadow.mp4" ||
      -e "$APP/Contents/Resources/AfterSetup.zip" || -e "$DEST" || -L "$DEST" ]]; then
  echo "Expected a movie-free Aeris build and an unused destination." >&2
  exit 1
fi
codesign --verify --deep --strict "$APP"
TEAM="$(codesign -dv "$APP" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
IDENTITY="${SIGN_IDENTITY:--}"
if [[ "$IDENTITY" = "-" && "$TEAM" != "not set" && -n "$TEAM" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning | awk -v team="($TEAM)" 'index($0,team) && /"Apple Development: / {print $2;exit}')"
  : "${IDENTITY:?Set SIGN_IDENTITY to match the signed input}"
fi
WORK="$(mktemp -d -t wisp-flight)"
trap 'rm -rf "$WORK"' EXIT
FULL="$WORK/Aeris.app"
ditto "$APP" "$FULL"
# Archive the complete signed app, including its ticket. Never patch signed
# resources or sign code on the user's Mac.
ditto -c -k --sequesterRsrc "$APP" "$FULL/Contents/Resources/AfterSetup.zip"
cp "$FILM" "$FULL/Contents/Resources/Meadow.mp4"
SIGN=(codesign --force --sign "$IDENTITY" --preserve-metadata=entitlements,flags)
[[ "$IDENTITY" != "Developer ID Application:"* ]] || SIGN+=(--timestamp)
"${SIGN[@]}" "$FULL"
codesign --verify --deep --strict "$FULL"
[[ "$(codesign -dv "$FULL" 2>&1 | sed -n 's/^TeamIdentifier=//p')" = "$TEAM" ]] || {
  echo "The two builds of Aeris must have the same signing team." >&2
  exit 1
}
ditto "$FULL" "$DEST"
