#!/usr/bin/env bash
# Builds a signed, notarized Aeris DMG you can open on any Mac without Gatekeeper warnings.
#
#   scripts/release.sh                 # Developer ID signing, notarization, stapling → build/release/Aeris-<version>.dmg
#   scripts/release.sh --verify-only   # sign an isolated app and verify, no notary request or DMG
#   scripts/release.sh --no-notarize   # sign and pack only (quick check of the signing)
#   SIGN_IDENTITY=- scripts/release.sh --no-notarize   # ad-hoc dry run, no certificate needed
#
# One-time setup (see docs/RELEASING.md):
#   1. Xcode ▸ Settings ▸ Accounts ▸ Manage Certificates ▸ + ▸ Developer ID Application
#   2. xcrun notarytool store-credentials wisp-notary --apple-id <you> --team-id <TEAMID>
#
# Environment:
#   SIGN_IDENTITY   codesign identity (default: the first "Developer ID Application" in your keychain)
#   NOTARY_PROFILE  notarytool keychain profile (default: wisp-notary)
set -euo pipefail
cd "$(dirname "$0")/.."

source scripts/release-support.sh
NOTARIZE=1
VERIFY_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --verify-only) NOTARIZE=0; VERIFY_ONLY=1 ;;
    --no-notarize) NOTARIZE=0 ;;
    -h|--help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; exit 64 ;;
  esac
done

NOTARY_PROFILE="${NOTARY_PROFILE:-wisp-notary}"
if [ -z "${SIGN_IDENTITY:-}" ]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | sort -u)"
fi
if [[ "$SIGN_IDENTITY" == *$'\n'* ]]; then
  echo "Multiple distribution identities found. Set SIGN_IDENTITY to the intended public identity." >&2
  exit 1
fi
if [ -z "$SIGN_IDENTITY" ]; then
  echo "No \"Developer ID Application\" certificate found in your keychain." >&2
  echo "Make one in Xcode ▸ Settings ▸ Accounts ▸ Manage Certificates ▸ + ▸ Developer ID Application." >&2
  exit 1
fi
if [ "$SIGN_IDENTITY" = "-" ] && [ "$NOTARIZE" = 1 ]; then
  echo "Apple won't notarize an ad-hoc build. Use --no-notarize for a dry run." >&2
  exit 64
fi

# Ad-hoc signatures can't carry a secure timestamp; Developer ID ones must.
TIMESTAMP=(--timestamp)
[ "$SIGN_IDENTITY" = "-" ] && TIMESTAMP=()

step() { printf '\n==> %s\n' "$*"; }

notarize() { # notarize <file>: submits, waits, prints Apple's log if it's turned down.
  local file="$1" result id status
  result="$WORK/notary.json"
  xcrun notarytool submit "$file" --keychain-profile "$NOTARY_PROFILE" --wait --output-format json >"$result"
  id="$(plutil -extract id raw -o - "$result")"
  status="$(plutil -extract status raw -o - "$result")"
  rm -f "$result"
  echo "Notarization $id: $status"
  if [ "$status" != "Accepted" ]; then
    xcrun notarytool log "$id" --keychain-profile "$NOTARY_PROFILE" >&2 || true
    exit 1
  fi
}

if [[ "$NOTARIZE" == 1 && "$SIGN_IDENTITY" != "Developer ID Application:"* ]]; then
  echo "Expected Developer ID Application" >&2; exit 1
fi
WORK="$(mktemp -d -t wisp-release)"
OUT="$WORK/release"
DERIVED="$WORK/DerivedData"
APP="$DERIVED/Build/Products/Release/Aeris.app"
trap 'scripts/unregister-temp.sh "$APP"; rm -rf "$WORK"' EXIT
ENTITLEMENTS=App/Wisp.entitlements
BUILD_SETTINGS=()
UPDATES=0
if [[ -n "${WISP_UPDATE_FEED:-}" || -n "${WISP_UPDATE_PUBLIC_KEY:-}" ]]; then
  : "${WISP_UPDATE_FEED:?Set the HTTPS update feed (docs/RELEASING.md)}"
  : "${WISP_UPDATE_PUBLIC_KEY:?Set the Sparkle public key}"
  if [[ "$SIGN_IDENTITY" == "-" ]]; then
    echo "Sparkle requires a matching signing team. Use an Apple Development identity for a local check." >&2
    exit 1
  fi
  sparkle_check
  sparkle_prepare
  UPDATES=1
  if [[ "$NOTARIZE" == 1 ]]; then
    [[ "$("$BIN/generate_keys" --account wisp-updates -p)" == "$WISP_UPDATE_PUBLIC_KEY" ]] ||
      { echo "Sparkle signing key mismatch" >&2; exit 1; }
  fi
fi
if [[ "$NOTARIZE" == 1 ]]; then
  xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null
fi
step "Building downloadable mods"
: "${WISP_MOD_BASE_URL:?Set an HTTPS mod directory for this release}"
WISP_SIGN_IDENTITY="$SIGN_IDENTITY" WISP_MOD_ARCHS="arm64 x86_64" scripts/package-mods.py Release
step "Building Release"
scripts/bootstrap.sh
if [[ -n "${WISP_PASSKEY_PROFILE:-}" ]]; then passkey_prepare; fi
xcodebuild -jobs "${WISP_BUILD_JOBS:-4}" -project Wisp.xcodeproj -scheme Wisp -configuration Release \
  -derivedDataPath "$DERIVED" -destination 'generic/platform=macOS' ${BUILD_SETTINGS[@]+"${BUILD_SETTINGS[@]}"} build -quiet

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$APP/Contents/Info.plist")"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist")"
mkdir -p "$OUT"
scripts/check-stock.sh "$APP" build/mods-Release

step "Signing Aeris $VERSION ($BUILD)"
SIGN=(codesign --force --options runtime ${TIMESTAMP[@]+"${TIMESTAMP[@]}"} --sign "$SIGN_IDENTITY")
# Sign libraries before the app.
while IFS= read -r -d '' lib; do
  "${SIGN[@]}" "$lib"
done < <(find "$APP/Contents" \( -name '*.dylib' -o -name '*.framework' -o -name '*.xpc' \) -print0)
if [[ "$UPDATES" == 1 ]]; then sparkle_embed; fi
if [[ -n "${WISP_PASSKEY_PROFILE:-}" ]]; then
  cp "$WISP_PASSKEY_PROFILE" "$APP/Contents/embedded.provisionprofile"
fi
"${SIGN[@]}" --entitlements "$ENTITLEMENTS" "$APP"
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ "$VERIFY_ONLY" == 1 ]]; then
  echo "Verified Aeris $VERSION ($BUILD)"
  exit 0
fi

staple_app() {
  local app="$1" zip="$OUT/Aeris-notarize.zip"
  ditto -c -k --keepParent "$app" "$zip"
  notarize "$zip"
  rm -f "$zip"
  xcrun stapler staple "$app"
}

ditto build/mods-Release "$OUT/mods"
if [ "$NOTARIZE" = 1 ]; then
  step "Notarizing Aeris"
  staple_app "$APP"
  if [[ "$UPDATES" == 1 ]]; then sparkle_package --account wisp-updates; fi
  step "Notarizing native mods"
  mkdir -p "$WORK/NativeMods"
  for file in "$OUT"/mods/*.wispmod; do
    if file -b "$file" | grep -q 'Mach-O'; then
      codesign --verify --strict "$file"
      cp "$file" "$WORK/NativeMods/$(basename "$file" .wispmod).dylib"
    fi
  done
  ditto -c -k --keepParent "$WORK/NativeMods" "$WORK/NativeMods.zip"
  notarize "$WORK/NativeMods.zip"
fi
step "Packing the DMG"
DMG="$OUT/Aeris-$VERSION.dmg"
scripts/make-dmg.sh "$APP" "$DMG" "$VERSION"
codesign --force ${TIMESTAMP[@]+"${TIMESTAMP[@]}"} --sign "$SIGN_IDENTITY" "$DMG"

if [ "$NOTARIZE" = 1 ]; then
  step "Notarizing the DMG"
  notarize "$DMG"
  xcrun stapler staple "$DMG"

  step "Checking with Gatekeeper"
  spctl --assess --type execute --verbose=2 "$APP"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
fi

python3 -I scripts/save-release.py "$OUT"
DMG="build/release/${DMG##*/}"
step "Done"
echo "$DMG ($(du -h "$DMG" | cut -f1))"
[ "$NOTARIZE" = 1 ] || echo "Not notarized: Gatekeeper will warn on other Macs."
