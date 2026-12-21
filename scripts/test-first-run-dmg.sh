#!/usr/bin/env bash
# Local macOS integration test. Optional argument: an existing release DMG to
# check for offline playback as well. No installation or GUI automation.
set -euo pipefail
cd "$(dirname "$0")/.."
WORK="$(mktemp -d -t wisp-flight-test)"
MOUNT=""
cleanup() {
  if [[ -n "$MOUNT" ]]; then
    scripts/unregister-temp.sh "$MOUNT/Aeris.app"
    hdiutil detach "$MOUNT" -quiet || true
  fi
  scripts/unregister-temp.sh "$WORK/fixture/Aeris.app"
  rm -rf "$WORK"
}
trap cleanup EXIT
copy_and_eject() {
  MOUNT="$(hdiutil attach -readonly -nobrowse -noautoopen "$1" | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)"
  [[ -d "$MOUNT/Aeris.app" ]]
  if [[ "$2" == "fixture" ]]; then "$MOUNT/Aeris.app/Contents/MacOS/Aeris" readonly; fi
  ditto "$MOUNT/Aeris.app" "$WORK/$2/Aeris.app"
  scripts/unregister-temp.sh "$MOUNT/Aeris.app"
  hdiutil detach "$MOUNT" -quiet
  MOUNT=""
  codesign --verify --deep --strict "$WORK/$2/Aeris.app"
  cmp App/FirstRun/Meadow.mp4 "$WORK/$2/Aeris.app/Contents/Resources/Meadow.mp4"
  echo "Ejected $2 disk before opening the copied app"
}
APP="$WORK/input/Aeris.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -swift-version 6 -parse-as-library Packages/WispKit/Sources/Shell/Onboarding/FirstRun{Film,App}.swift \
  Tools/FirstRun/Probe.swift -o "$APP/Contents/MacOS/Aeris"
plutil -create xml1 "$APP/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string com.wisp.browser "$APP/Contents/Info.plist"
plutil -insert CFBundleExecutable -string Aeris "$APP/Contents/Info.plist"
plutil -insert CFBundleVersion -string 1 "$APP/Contents/Info.plist"
codesign --force --sign "${SIGN_IDENTITY:--}" "$APP"
scripts/pack-first-run-app.sh "$APP" "$WORK/stage/Aeris.app"
hdiutil create -volname 'Aeris Flight Check' -srcfolder "$WORK/stage" -fs HFS+ -format UDZO "$WORK/test.dmg" -quiet
copy_and_eject "$WORK/test.dmg" fixture
COPY="$WORK/fixture/Aeris.app"
"$COPY/Contents/MacOS/Aeris" interrupt
codesign --verify --deep --strict "$COPY"
"$COPY/Contents/MacOS/Aeris" finish
codesign --verify --deep --strict "$COPY"
diff -qr "$APP" "$COPY"
"$COPY/Contents/MacOS/Aeris" clean
if [[ $# -gt 0 ]]; then
  copy_and_eject "$1" release
  FULL="$WORK/release/Aeris.app"
  SLIM="$WORK/after/Aeris.app"
  "$COPY/Contents/MacOS/Aeris" inspect "$FULL"
  ditto -x -k "$FULL/Contents/Resources/AfterSetup.zip" "$SLIM"
  codesign --verify --deep --strict "$SLIM"
  cmp "$FULL/Contents/Info.plist" "$SLIM/Contents/Info.plist"
  [[ ! -e "$SLIM/Contents/Resources/Meadow.mp4" && ! -e "$SLIM/Contents/Resources/AfterSetup.zip" ]]
  du -sh "$FULL" "$SLIM"
fi
