#!/usr/bin/env bash
# Sourced by release.sh. Keep the dependency out of normal builds, including offline builds.
sparkle_check() {
  python3 -I - "$WISP_UPDATE_FEED" "$WISP_UPDATE_PUBLIC_KEY" <<'PY'
import base64, sys, urllib.parse
url, key = sys.argv[1:]
feed = urllib.parse.urlsplit(url)
if (feed.scheme != "https" or not feed.hostname or feed.username is not None or feed.password is not None
        or not feed.path.endswith("/appcast.xml") or feed.query or feed.fragment or any(c.isspace() for c in url)):
    sys.exit("WISP_UPDATE_FEED must be a public HTTPS URL ending in /appcast.xml")
try:
    valid = len(base64.b64decode(key, validate=True)) == 32
except ValueError:
    valid = False
if not valid:
    sys.exit("Expected the public EdDSA key printed by Sparkle generate_keys")
PY
}

sparkle_prepare() {
  local archive="${WISP_SPARKLE_ARCHIVE:-$WORK/Sparkle.zip}"
  if [[ -z "${WISP_SPARKLE_ARCHIVE:-}" ]]; then
    curl -fLsS --proto '=https' --proto-redir '=https' --retry 2 \
      https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip -o "$archive"
  fi
  [[ "$(shasum -a 256 "$archive" | awk '{print $1}')" == f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15 ]] ||
    { echo "Sparkle archive checksum mismatch" >&2; return 1; }
  ditto -x -k "$archive" "$WORK/sparkle"
  SPARKLE="$WORK/sparkle/Sparkle.xcframework/macos-arm64_x86_64"
  BIN="$WORK/sparkle/bin"
  BUILD_SETTINGS=('OTHER_SWIFT_FLAGS=$(inherited) -DWISP_SPARKLE'
                  "FRAMEWORK_SEARCH_PATHS=\$(inherited) \"$SPARKLE\""
                  'LD_RUNPATH_SEARCH_PATHS=$(inherited) @executable_path/../Frameworks')
}

sparkle_embed() {
  local info="$APP/Contents/Info.plist" fw="$APP/Contents/Frameworks/Sparkle.framework"
  local version="$fw/Versions/B" helper
  ditto "$SPARKLE/Sparkle.framework" "$fw"
  cp "$WORK/sparkle/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE"
  plutil -insert SUFeedURL -string "$WISP_UPDATE_FEED" "$info"
  plutil -insert SUPublicEDKey -string "$WISP_UPDATE_PUBLIC_KEY" "$info"
  plutil -insert SURequireSignedFeed -bool YES "$info"
  plutil -insert SUVerifyUpdateBeforeExtraction -bool YES "$info"
  # Sparkle asks users whether they want background checks and automatic installation.
  for helper in "$version"/XPCServices/*.xpc "$version/Autoupdate" "$version/Updater.app" "$fw"; do
    "${SIGN[@]}" --preserve-metadata=entitlements "$helper"
  done
  otool -L "$APP/Contents/MacOS/Aeris" | grep -F 'Sparkle.framework/' >/dev/null
}

sparkle_package() {
  local updates="$OUT/updates"
  mkdir -p "$updates"
  ditto -c -k --keepParent "$APP" "$updates/Aeris-$VERSION-$BUILD.zip"
  "$BIN/generate_appcast" "$@" --download-url-prefix "${WISP_UPDATE_FEED%/*}/" "$updates"
  grep -q 'sparkle:edSignature=' "$updates/appcast.xml"
}

passkey_prepare() {
  security cms -D -i "$WISP_PASSKEY_PROFILE" -o "$WORK/profile.plist"
  python3 -I - "$WORK/profile.plist" App/Wisp.entitlements "$WORK/Wisp.entitlements" "$SIGN_IDENTITY" <<'PY'
import datetime, plistlib, sys
profile_path, base, output, identity = sys.argv[1:]
with open(profile_path, 'rb') as f:
    profile = plistlib.load(f)
grants = profile["Entitlements"]
team = grants["com.apple.developer.team-identifier"]
app = grants["com.apple.application-identifier"]
capability = "com.apple.developer.web-browser.public-key-credential"
if (grants.get(capability) is not True or team not in profile["TeamIdentifier"]
        or not identity.endswith("("+team+")") or app != team + ".com.wisp.browser"
        or profile["ExpirationDate"] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None)
        or not profile.get("ProvisionsAllDevices") or grants.get("get-task-allow")):
    sys.exit("Expected an unexpired Aeris Developer ID profile with the browser passkey capability and signing team")
with open(base, 'rb') as f:
    entitlements = plistlib.load(f)
for key in ("com.apple.application-identifier", "com.apple.developer.team-identifier", capability):
    entitlements[key] = grants[key]
with open(output, 'wb') as f:
    plistlib.dump(entitlements, f)
PY
  ENTITLEMENTS="$WORK/Wisp.entitlements"
}
