#!/usr/bin/env bash
# Packs Aeris.app into a DMG whose window is Aeris's own: a night sky with a gust blowing Aeris toward Applications
# (drawn by Tools/make-dmg-background.swift), Aeris's icon on the disk, and the icons placed on the drawing.
#
#   scripts/make-dmg.sh <Aeris.app> <output.dmg> [version]
#
# Finder lays the window out (through AppleScript), so the first run may ask to let your terminal control Finder.
# Called by scripts/release.sh; run it alone to try a new look without rebuilding Aeris.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?Usage: make-dmg.sh <Aeris.app> <output.dmg> [version]}"
DMG="${2:?Usage: make-dmg.sh <Aeris.app> <output.dmg> [version]}"
VERSION="${3:-}"

# Must match `DMGLayout` in Tools/make-dmg-background.swift.
WIDTH=660 HEIGHT=400 ICON_SIZE=112
WISP_X=170 WISP_Y=196 APPS_X=490 APPS_Y=196

WORK="$(mktemp -d -t wisp-dmg)"
MOUNT=""
cleanup() {
  if [[ -n "$MOUNT" ]]; then
    "$ROOT/scripts/unregister-temp.sh" "$MOUNT/Aeris.app"
    hdiutil detach "$MOUNT" -quiet -force 2>/dev/null || true
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT

echo "Drawing the window"
swiftc -O "$ROOT/Tools/make-dmg-background.swift" -o "$WORK/make-background"
"$WORK/make-background" "$WORK/art" "$VERSION" >/dev/null

STAGE="$WORK/stage"
mkdir -p "$STAGE/.background"
# One TIFF with the 1x and 2x pictures, so Finder picks the sharp one on Retina screens.
tiffutil -cathidpicheck "$WORK/art/background.png" "$WORK/art/background@2x.png" \
  -out "$STAGE/.background/background.tiff" 2>/dev/null
codesign --verify --deep --strict "$APP"
ditto "$APP" "$STAGE/Aeris.app"
ln -s /Applications "$STAGE/Applications"
if [ -f "$APP/Contents/Resources/AppIcon.icns" ]; then
  cp "$APP/Contents/Resources/AppIcon.icns" "$STAGE/.VolumeIcon.icns"
fi

echo "Laying it out in Finder"
SIZE_MB=$(( $(du -sm "$STAGE" | cut -f1) + 20 ))
hdiutil create -volname "Aeris" -srcfolder "$STAGE" -fs HFS+ -format UDRW -size "${SIZE_MB}m" -ov "$WORK/rw.dmg" -quiet
# Another disk called "Aeris" may be mounted, so use whatever mount point we get, not the name.
MOUNT="$(hdiutil attach "$WORK/rw.dmg" -readwrite -noverify -noautoopen | sed -n 's|.*\(/Volumes/.*\)$|\1|p' | head -1)"
[ -d "$MOUNT" ] || { echo "Couldn't mount the DMG." >&2; exit 1; }
[ -f "$MOUNT/.VolumeIcon.icns" ] && SetFile -a C "$MOUNT"

# Window bounds include the title bar; the content area is WIDTH × HEIGHT.
osascript - "$MOUNT" <<APPLESCRIPT
on run argv
  set mountPath to item 1 of argv
  tell application "Finder"
    set theDisk to item (POSIX file mountPath as alias)
    -- With "prefer tabs", the new window may join an open one and resize it; put those back afterwards.
    set savedWindows to {}
    set windowIDs to id of every Finder window
    repeat with windowID in windowIDs
      set end of savedWindows to {contents of windowID, bounds of Finder window id (contents of windowID)}
    end repeat
    -- A window of its own: with "open in tabs", opening the disk would make it a tab of another window,
    -- which keeps that window's size and silently drops the background picture.
    set theWindow to make new Finder window
    set target of theWindow to theDisk
    set current view of theWindow to icon view
    set toolbar visible of theWindow to false
    set statusbar visible of theWindow to false
    set sidebar width of theWindow to 0
    set bounds of theWindow to {200, 120, 200 + $WIDTH, 120 + $HEIGHT + 28}
    set options to icon view options of theWindow
    set arrangement of options to not arranged
    set icon size of options to $ICON_SIZE
    set text size of options to 13
    set label position of options to bottom
    set shows item info of options to false
    set shows icon preview of options to true
    set background picture of options to file ".background:background.tiff" of theDisk
    set position of item "Aeris.app" of theDisk to {$WISP_X, $WISP_Y}
    set position of item "Applications" of theDisk to {$APPS_X, $APPS_Y}
    delay 1
    close theWindow
    repeat with saved in savedWindows
      try
        set bounds of Finder window id (item 1 of saved) to (item 2 of saved)
      end try
    end repeat
  end tell
end run
APPLESCRIPT

# Finder writes .DS_Store a moment later; wait for it before packing.
for _ in $(seq 1 20); do
  [ -f "$MOUNT/.DS_Store" ] && break
  sleep 0.5
done
sleep 1
rm -rf "$MOUNT/.fseventsd" "$MOUNT/.Trashes" 2>/dev/null || true
sync
"$ROOT/scripts/unregister-temp.sh" "$MOUNT/Aeris.app"
hdiutil detach "$MOUNT" -quiet
MOUNT=""

echo "Compressing"
rm -f "$DMG"
hdiutil convert "$WORK/rw.dmg" -format UDZO -imagekey zlib-level=9 -o "$DMG" -quiet
