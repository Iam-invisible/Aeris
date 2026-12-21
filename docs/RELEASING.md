# Releasing Aeris

## GitHub updates in the stock browser

The app checks [public Aeris releases](https://github.com/Iam-invisible/Aeris/releases). Publishing a Git tag or changing the description alone does not trigger an update. People with an earlier Preview 4 must download this replacement ZIP once to get automatic installation.

1. Pick a higher version. For the next preview set `CURRENT_PROJECT_VERSION` to `5` in `project.yml` and use tag `v0.1.0-preview.5`. The preview tag uses `MARKETING_VERSION` and the build number. For a stable build set `AerisReleaseTag` to `v$(MARKETING_VERSION)` and publish a matching tag such as `v0.1.0`. Increment the marketing version for each subsequent stable release.
2. Set `WISP_MOD_BASE_URL` to the exact HTTPS download directory for the new tag before building. For example, use `https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0-preview.5/`. Run `scripts/build.sh Release` for a preview or follow the signed DMG procedure below. Check the built app’s `Contents/Info.plist` for the expanded `AerisReleaseTag`.
3. Create a draft GitHub Release. Attach the signed ZIP as `Aeris-macOS.zip` or the signed DMG as `Aeris-0.1.0.dmg` (substitute the marketing version) or `Aeris.dmg`. Upload the matching mod files. Keep the package files at their original URLs for existing installations.
4. Add a `## What’s New` section with short bullets. Start the next section with a separate level-two heading. The app shows this section as plain text with a link to the full release. Verify assets and publish. Mark previews as prereleases. Use **Aeris → Check for Updates…** in an older build to check immediately.
5. Clients inspect the 20 most recent public releases. Preview users see newer previews and stable versions. Stable users see only stable releases. A successful automatic check defers another for six hours. The Update button downloads and installs the signed app, then transfers open tabs to the replacement. Sparkle-configured distributions retain their own updater.

### One-click installation checks

- Keep the bundle identifier, signing team and designated requirement compatible with the previously distributed app. A change of signing identity may require a manual installation. Sign disk images as well as the app. Only a complete GitHub asset with a SHA-256 digest is eligible for installation.
- Preview ZIPs should use the stock build layout with a single `Aeris.app` directory and no symbolic links. The updater reads regular file contents with a 256 MB expanded limit. The download limit is 150 MB. Test a real downloaded upgrade on a separate Mac before production distribution. A production build needs Developer ID and notarization for reliable Gatekeeper acceptance.
- Close other installs and finish downloads before starting an update. The old process keeps running until the next process accepts the open windows. A failed launch or handoff swaps the previous bundle back. An unwritable app or a changed signing requirement needs a manual replacement.
- The GitHub build passes normal, Space and private windows over a one-use local connection. Private cookies and unsaved form edits cannot be guaranteed across restarts. There is no on-disk private tab list. The update sheet warns if a page may have edits.

For an exceptional same-tag app-only replacement, set `AERIS_EXISTING_CATALOG_SHA256` to the hash of the catalog from the previously verified app and provide the original `build/StockCatalog.json` and `build/mods-Release`. The build checks the catalog hash, URL and all package hashes. Never use this option to ship changed mods. Same-tag replacements cannot trigger a newer-version prompt.

`scripts/release.sh` builds a Release copy of Aeris (Apple silicon and Intel), signs it with your Developer ID,
notarizes it, staples it and packs `build/release/Aeris-<version>.dmg`.

## One-time setup
A signed download exposes the certificate’s team name and team ID. With individual enrollment this can be a personal name. Check [organization eligibility and membership fees](https://developer.apple.com/help/account/membership/program-enrollment/) before enrolling. Anyone who needs to keep their name private should check the actual identity before distribution.

1. In Xcode, go to Settings → Accounts → your paid team → Manage Certificates → **+** → **Developer ID Application**. See [Apple’s Developer ID instructions](https://developer.apple.com/help/account/certificates/create-developer-id-certificates). Apple Development is for local use.
2. At [account.apple.com](https://account.apple.com), go to Sign-In and Security → App-Specific Passwords and generate one for Aeris. See [Apple’s guide](https://support.apple.com/en-us/102654).
3. From the project folder, run `scripts/setup-notary.sh` in your own Terminal. Read the signer name. Stop if it is unsuitable for public distribution. Enter your Apple Account email and type the app-specific password at the Apple prompt. The script detects your team ID and saves a validated `wisp-notary` profile in Keychain. Keep passwords, private keys, and screenshots of this step private. This step does not submit any files.
4. If you have several Developer ID identities, set `SIGN_IDENTITY` to the full name of the one you intend to use for both setup and release.

## Mod hosting

Choose an unused GitHub Release tag and set its HTTPS directory before building. The assets belong to that exact build. Re-signing or rebuilding them after packaging changes the digests. Keep older tags available.

```sh
export WISP_MOD_BASE_URL="https://github.com/Iam-invisible/Aeris/releases/download/v0.1.0/"
scripts/release.sh
```

The default distribution build needs a Developer ID Application identity and a notary profile. The app update feed is optional. Supply both Sparkle settings together to enable it. See [the store guide](MODS.md) for the difference between a local Debug feed and production.

## Optional update signing and passkeys
Use the [Sparkle integration guide](https://sparkle-project.org/documentation/) and [publishing guide](https://sparkle-project.org/documentation/publishing/). The release helper verifies Sparkle 2.11.0 against its [package checksum](https://github.com/sparkle-project/Sparkle/blob/2.11.0/Package.swift). For offline builds set WISP_SPARKLE_ARCHIVE to that exact Swift Package Manager zip.

1. From the verified distribution run `bin/generate_keys --account wisp-updates` once. Back up the signing key securely. Set `WISP_UPDATE_PUBLIC_KEY` to the printed public key and `WISP_UPDATE_FEED` to the production HTTPS URL ending in `/appcast.xml`. The release preflight checks the Keychain entry, identity and notary profile. Keep signing secrets out of the environment and repository.
2. When Apple grants browser passkeys, set `WISP_PASSKEY_PROFILE` to the Aeris Developer ID provisioning profile. The release checks its team, expiry, app ID, distribution scope and capability, signs with a temporary entitlements file and embeds the profile in Aeris. Passwords is available as a separate mod. Verify actual creation and authentication on the signed app before claiming passkeys.
3. For a local check set `SIGN_IDENTITY` to a matching Apple Development identity and run `scripts/release.sh --verify-only`. This produces a separate signed build without notarization or publishing. Use a dedicated test feed and test key. A normal Debug or benchmark build does not link Sparkle.
4. For production use the full Developer ID Application identity name. The release prepares `build/release/updates` with the stapled movie-free ZIP and signed appcast. Upload the versioned ZIP alongside the feed first, then replace the feed. Keep old archives available. Verify an installed previous build can check, download, relaunch and retain its session. The script never publishes files. Sparkle asks before enabling automatic checks and downloads.

## Each release
1. Bump `MARKETING_VERSION` (and `CURRENT_PROJECT_VERSION`) in `project.yml`.
2. `scripts/release.sh`. It takes a few minutes: three notarization waits (the browser, a ZIP of signed native mods, and the DMG).
3. Upload the matching `build/release/mods/*.wispmod` files and the DMG to the selected GitHub Release. Check every downloaded file against the catalog before announcing it. Native libraries rely on Apple’s online ticket lookup.
4. Open the DMG on another Mac (or another user account), drag Aeris to Applications, eject the DMG and open Aeris offline. No warning should show.

The release script keeps one local set of deliverables. Archive anything you need to keep before the next release. Only a successful run replaces `build/release`. The script checks the previous files against `.aeris-outputs.json` and stops if it finds changes, extra files or links. Move any older unmanaged release aside first. The temporary app and compiler files are removed on exit. Use `--verify-only` to check signing without replacing deliverables.

Options: `--no-notarize` signs and packs only. `SIGN_IDENTITY=- scripts/release.sh --no-notarize` is an ad-hoc
dry run that needs no certificate. `SIGN_IDENTITY` and `NOTARY_PROFILE` pick a different certificate or saved login.

## The DMG window
`scripts/make-dmg.sh` (called by `release.sh`) packs the DMG with Aeris's own install window. It's a night sky with
Aeris's wind lines, and a smoky gust that blows from Aeris toward Applications and ends in the brand curl. The wordmark
and "Drag Aeris into Applications" sit on top and the version at the bottom. The disk also uses Aeris's icon.
- The picture is drawn by `Tools/make-dmg-background.swift` (1x and 2x, joined into one TIFF), so it needs no
  image in the repo and always shows the right version.
- Finder lays the window out through AppleScript, so the first run asks to let your terminal control Finder. Allow it.
- Finder draws the names under the icons itself: black in Light Mode, white in Dark Mode. Each name sits on a
  mid-gray plate so both read.
- Icon positions live in two places that must match: `DMGLayout` in the Swift file and the numbers at the top of
  `make-dmg.sh`.
- To try a new look with an existing signed app, pass its path to `scripts/make-dmg.sh /Applications/Aeris.app /tmp/test.dmg 0.1.0`.
- If the Mac is set to prefer tabs (System Settings ▸ Desktop & Dock ▸ Prefer tabs when opening documents: Always),
  the DMG opens as a tab of an open Finder window, with a tab bar on top. People with the default setting get a
  window of its own.

## What gets signed, and how
- Sign loose libraries before the browser. Sign the native mod binaries separately with the same identity, hardened runtime and secure timestamps. The mod package builder embeds the web app template only in the Web apps mod.
- The stock DMG contains one copy of Aeris. The old offline film packaging scripts are for the previous shell only.
- If notarization fails, the script prints Apple’s log.

## Remaining checks

Verify the production app and native downloads with Gatekeeper on another Mac. Test signed upgrades and passkeys separately.
