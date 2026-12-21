#!/usr/bin/env bash
# Offline, current-user installation for people who open Aeris after ejecting the installer.
# Usage: scripts/make-first-run-pkg.sh path/to/Aeris.app path/to/Aeris.pkg
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?Pass the signed Aeris.app}"
OUTPUT="${2:?Pass the output .pkg path}"
if [[ ! -f "$APP/Contents/MacOS/Aeris" || -e "$APP/Contents/Resources/Meadow.mp4" ]]; then
  echo "Build the version of Aeris without a bundled recording first." >&2
  exit 1
fi
WORK="$(mktemp -d -t wisp-offline)"
trap 'rm -rf "$WORK"' EXIT
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$APP/Contents/Info.plist")"
CACHE="$WORK/root/Library/Caches/com.wisp.browser.FirstRun"
mkdir -p "$WORK/root/Applications" "$CACHE"
ditto "$APP" "$WORK/root/Applications/Aeris.app"
cp "$ROOT/App/FirstRun/Meadow.mp4" "$CACHE/Meadow.mp4"
# Replace an older copy in ~/Applications as a unit, including any old sealed film.
# Never relocate this payload to a system-wide copy of Aeris.
pkgbuild --analyze --root "$WORK/root" "$WORK/components.plist"
python3 - "$WORK/components.plist" <<'PY'
import pathlib, plistlib, sys
path = pathlib.Path(sys.argv[1])
components = plistlib.loads(path.read_bytes())
for component in components:
    component["BundleIsRelocatable"] = False
    component["BundleOverwriteAction"] = "upgrade"
path.write_bytes(plistlib.dumps(components))
PY
pkgbuild --root "$WORK/root" --component-plist "$WORK/components.plist" --install-location / \
  --identifier com.wisp.browser.offline --version "$VERSION" "$WORK/FirstRun.pkg"
cat > "$WORK/distribution.xml" <<XML
<installer-gui-script minSpecVersion="2">
  <title>Aeris</title>
  <domains enable_anywhere="false" enable_currentUserHome="true" enable_localSystem="false"/>
  <options customize="never" require-scripts="false" hostArchitectures="arm64,x86_64"/>
  <choices-outline><line choice="wisp"/></choices-outline>
  <choice id="wisp" visible="false"><pkg-ref id="com.wisp.browser.offline"/></choice>
  <pkg-ref id="com.wisp.browser.offline" version="$VERSION" auth="none">FirstRun.pkg</pkg-ref>
</installer-gui-script>
XML
if [[ -n "${INSTALLER_IDENTITY:-}" ]]; then
  set -- --sign "$INSTALLER_IDENTITY" --timestamp
else
  set --
  echo 'Local test package only. For distribution set INSTALLER_IDENTITY and notarize the finished package.'
fi
productbuild --distribution "$WORK/distribution.xml" --package-path "$WORK" "$@" "$OUTPUT"
