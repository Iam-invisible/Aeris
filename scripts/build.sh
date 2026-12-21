#!/usr/bin/env bash
# Builds Aeris. Usage: scripts/build.sh [Debug|Release]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIG="${1:-Debug}"
case "$CONFIG" in Debug|Release) ;; *) echo "Expected Debug or Release" >&2; exit 64 ;; esac
# Xcode signs ad hoc, and an ad-hoc signature changes with every build: macOS then treats each build as a new
# app and asks for your login password before Aeris can read its Keychain keys (typed text, passwords). So the
# finished app is signed again with this Mac's Apple Development certificate, if it has one, whose signature
# stays the same across builds: "Always Allow" then sticks. WISP_SIGN_IDENTITY picks another identity, or "-"
# keeps ad hoc. Done here rather than in project.yml so no personal certificate or team ends up in the repo.
IDENTITY="${WISP_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk '/"Apple Development: /{print $2}' | sort | head -1)}"
export WISP_SIGN_IDENTITY="${IDENTITY:--}"
ARCH_FLAGS=()
if [[ "$CONFIG" == Release ]]; then
  export WISP_MOD_BASE_URL="${WISP_MOD_BASE_URL:-https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0-preview.4/}"
  export WISP_MOD_ARCHS="${WISP_MOD_ARCHS:-arm64 x86_64}"
  ARCH_FLAGS=("ARCHS=$WISP_MOD_ARCHS" ONLY_ACTIVE_ARCH=NO)
fi
if [[ "$CONFIG" == Release && -n "${AERIS_EXISTING_CATALOG_SHA256:-}" ]]; then
  # An app-only replacement must keep the exact catalog already distributed with this tag.
  python3 -I - <<'PY'
import hashlib, json, os, pathlib
data = pathlib.Path('build/StockCatalog.json').read_bytes()
if (hashlib.sha256(data).hexdigest() != os.environ['AERIS_EXISTING_CATALOG_SHA256']
        or json.loads(data)['source'] != os.environ['WISP_MOD_BASE_URL']):
    raise SystemExit('Existing catalog does not match this release')
PY
else
  scripts/package-mods.py "$CONFIG"
fi
scripts/bootstrap.sh
WORK="$(mktemp -d -t aeris-build)"
APP="$WORK/DerivedData/Build/Products/$CONFIG/Aeris.app"
trap 'scripts/unregister-temp.sh "$APP"; rm -rf "$WORK"' EXIT
xcodebuild -project Wisp.xcodeproj -scheme Wisp -configuration "$CONFIG" \
  -derivedDataPath "$WORK/DerivedData" -destination 'platform=macOS' ${ARCH_FLAGS[@]+"${ARCH_FLAGS[@]}"} build -quiet

if [ -n "$IDENTITY" ] && [ "$IDENTITY" != "-" ]; then
  SIGN=(codesign --force --options runtime --sign "$IDENTITY" --preserve-metadata=entitlements)
  # Sign loose libraries before the outer bundle.
  while IFS= read -r -d '' lib; do
    codesign --force --sign "$IDENTITY" "$lib" 2>/dev/null
  done < <(find "$APP/Contents" \( -name '*.dylib' -o -name '*.framework' -o -name '*.xpc' \) -print0)
  "${SIGN[@]}" "$APP" 2>/dev/null
fi
scripts/check-stock.sh "$APP" "build/mods-$CONFIG"
# Keep a launchable build without leaving another browser for macOS to discover.
ARCHIVE="build/Aeris-$CONFIG.zip"
ditto -c -k --keepParent "$APP" "$WORK/Aeris.zip"
mv -f "$WORK/Aeris.zip" "$ARCHIVE"
echo "Built $ARCHIVE ($(du -h "$ARCHIVE" | cut -f1))"
