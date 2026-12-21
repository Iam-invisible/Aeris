#!/usr/bin/env bash
# Xcode and macOS can register an app before anyone opens it. Remove only the
# temporary path we own, never every app sharing the installed browser's ID.
set -eu
app="${1:?Expected a temporary Aeris.app path}"
tmp="${TMPDIR:-/tmp}"
case "$app" in
  "${tmp%/}"/*/Aeris.app|/Volumes/Aeris*/Aeris.app)
    if [[ -d "$app" && ! -L "$app" ]]; then
      /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister \
        -u "$app" >/dev/null 2>&1 || true
    fi ;;
esac
