# Downloadable mods

Aeris opens with zero first-party mods installed. Start browsing skips the entire offer. Spaces, Shields and Passwords each have a Get button on the welcome screen. Settings → Choose optional tools brings the offer back.

Choose Mods in the sidebar. Use Installed to see downloads, switch one off to pause it, or choose Uninstall to delete it. My tools shows the actions available in normal tabs. Filters, sounds and automatic page effects work as soon as they are enabled. Use the Extensions category for Chrome Web Store links. WebKit compatibility varies. Review the permission prompt before adding an extension.

## Upgrading from Wisp

Aeris keeps the original profile, preferences, Keychain services and web app folder. Quit Wisp before using Aeris with that profile. Under Mods → Installed, choose Update for any package marked Needs an update. A new build can require new signed binaries.

## Where the bytes live

- Aeris.app contains browser code, app artwork and a signed-in-bundle catalog of titles, descriptions, tags, byte counts and SHA-256 digests. The stock build has a source allowlist in `Packages/Package.swift`. The developer package in `Packages/WispKit` retains the previous full shell and its tests.
- Each Get fetches one `.wispmod` asset. There is no automatic starter pack. Downloads use an ephemeral URL session. Aeris checks size and digest, then writes one file atomically in `~/Library/Application Support/Wisp/Mods`. Missing files cannot be enabled by an old preference. An invalid or mismatched file needs an update or removal.
- Only the pinned first-party binary can create a native panel. The loader copies the verified bytes into a temporary private directory and unlinks that copy immediately after loading. A loaded Swift image can stay mapped until quit. Removal closes the panel and unlinks its installed file immediately. There is no third-party native plug-in API.
- Shields downloads filter sources only after opt-in and compiles them in a short-lived process. Uninstall stops the worker, clears profile rules and deletes the new `ModRules` directory. The earlier full browser’s separate Shields directory is untouched. Refresh an open site to see all changes.
- The browser preserves your own documents, saved notes, encrypted vault, independent web apps and Space sign-ins. Removing a third-party extension is separate. Removing an Aeris mod never uninstalls Spotify, Proton VPN or another provider.
- Recommendations use tags from installed mods on this Mac, even when paused. The store sends no history, page contents, or installed-mod list to a recommendation service. GitHub receives individual download requests.

## Building and testing

Run `scripts/build.sh` for `build/Aeris-Debug.zip`. It checks the app against the external files before archiving it. The developer build reads local packages from `build/mods-Debug`. Keep that directory beside the checkout during testing. The app bundle itself contains no fallback payloads. The release build only accepts HTTPS downloads.

```sh
scripts/build.sh
WISP_MOD_TEST_FEED="$PWD/build/StockCatalog.json" scripts/test.sh
```

Set `WISP_MOD_SCREENSHOTS` to an existing output directory for optional off-screen setup, store and Notes renders. The package integration tests use temporary installation directories. Run them only against a catalog you built or verified yourself.

## Preview scope

The 80 entries include all 56 designs and sounds from Aeris’s original local catalog. Tools in this first port have a smaller scope than their full-shell counterparts. For example, Passwords offers manual save and fill on the exact HTTPS host, Spaces opens an isolated window, Reader shows article text, screenshots capture the visible area, and the assistant uses Apple Intelligence. The timers and page watch run with their panel open. The new shell does not migrate previous windows, locked Spaces or full-shell settings. Existing bookmarks, history and the password vault retain their original storage locations.

Some earlier features still need separate packages. These include the full Student Desk, Rewind, Live Tabs, Spicetify Marketplace, legacy password autofill and imports, advanced profile tools, and external chat providers. The standard tabs, private windows, navigation, bookmarks, history, downloads, site permission prompts and extension support are in the host. Only select extensions you trust. Private tabs exclude third-party extensions and page tools.
