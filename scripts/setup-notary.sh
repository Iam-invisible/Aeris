#!/usr/bin/env bash
# One-time local setup. Only Apple's notarytool receives the app-specific password.
set -euo pipefail
profile="${NOTARY_PROFILE:-wisp-notary}"
identities="$(security find-identity -v -p codesigning |
  sed -n 's/.*"\(Developer ID Application:[^"]*\)".*/\1/p' | sort -u)"
if [[ -z "$identities" ]]; then
  echo "No Developer ID Application certificate with a private key was found."
  echo "In Xcode, open Settings > Accounts > Manage Certificates > + > Developer ID Application."
  exit 1
fi
if [[ -z "${SIGN_IDENTITY:-}" && "$identities" == *$'\n'* ]]; then
  printf 'Choose a signing identity first. Set SIGN_IDENTITY to one of these names in Terminal.\n%s\n' "$identities"
  exit 1
fi
identity="${SIGN_IDENTITY:-$identities}"
if ! grep -Fqx -- "$identity" <<<"$identities"; then
  echo "The selected Developer ID Application identity is unavailable."
  exit 1
fi
team="$(sed -nE 's/.*\(([A-Z0-9]{10})\)$/\1/p' <<<"$identity")"
if [[ -z "$team" ]]; then echo "Could not identify the signing team."; exit 1; fi
printf 'Anyone who downloads a signed app can inspect this name and team ID.\n%s\n' "$identity"
read -r -p "Set up local notarization for this public identity? [y/N] " answer
case "$answer" in y|Y|yes|YES) ;; *) echo "No changes made."; exit 1 ;; esac
read -r -p "Apple Account email for this team: " account
[[ -n "$account" ]] || exit 1
echo "Use an app-specific password from account.apple.com at the Apple prompt."
xcrun notarytool store-credentials "$profile" --apple-id "$account" --team-id "$team" --validate
echo "Keychain setup complete. Nothing has been submitted or published."
