# Aeris, a lightweight WebKit browser for macOS with Chrome extensions

## Context
You want a macOS browser with Arc-level polish and animation that is far lighter than Chromium browsers: small download, low RAM, pages that feel instant. It also needs to install Chrome Web Store extensions, block ads and cookie banners, and have a deep, customizable onboarding. The project folder is empty. Your machine is an M1 with 8 GB RAM, macOS 27.2, Xcode 27.2 and Swift 6.4. An 8 GB M1 is the main machine we'll tune for. ChatGPT will also work on this codebase, so documentation and handoff notes are first-class deliverables.

**Decisions from Q&A**
- macOS first, with the core structured so it can be shared with iOS/iPadOS later.
- Minimum macOS 15.4, the first version with `WKWebExtension`. Liquid Glass on macOS 26+, frosted fallback on 15.
- Ship as a signed, notarized direct download with auto-updates.
- I build, you review and test.
- Layout is picked in onboarding: vertical sidebar (left or right) or compact tabs (top or bottom).
- Spaces with optional isolated profiles.
- Liquid Glass with theme colors, plus a one-click Lightweight Mode that turns glass and blur off.
- Rich spring animations with Calm / Default / Snappy / Off settings. macOS Reduce Motion is respected.
- Smart prefetch and adaptive tab sleep.
- On-device AI only (macOS 26+, opt-in).
- Passwords: a built-in Keychain manager and full support for password-manager extensions.
- iCloud sync in a later phase.
- Import auto-detects every installed browser.
- New tab shows the command bar over a backdrop, with no web page loaded.
- Every feature you listed, plus all 8 suggested extras.

The browser is named **Aeris**. Keep `Brand.name` and `PRODUCT_NAME` in sync. The original Wisp storage identifiers stay fixed.

## Architecture

**Stack:** Swift 6, an AppKit shell, SwiftUI for UI surfaces, the Observation framework and Core Animation springs.
- AppKit owns windows, the web-view hierarchy and the tab strip, because that's where performance matters.
- SwiftUI is used for the sidebar rows, command bar, onboarding, settings and panels.
- The page engine is the system WebKit (`WKWebView`). Nothing is bundled, which keeps the app tiny and means security patches arrive with macOS updates.

**Dependencies are kept near zero:**
- GRDB.swift (SQLite with FTS5) for history, bookmarks and the session database.
- Sparkle 2 for updates.
- Injected JavaScript, loaded only when a feature is used:
  - Readability.js (Apache-2.0)
  - Dark Reader engine (MIT)
  - DuckDuckGo autoconsent (MPL-2.0)
- XcodeGen (dev-only) generates the Xcode project from a text `project.yml`. That keeps the project merge-friendly for two AI collaborators.

**Layout: one app target plus local Swift packages.** Each feature is its own module and is created lazily, so a disabled feature costs no RAM.
```
App/                    thin app target, Info.plist, entitlements, assets
Packages/
  BrowserCore/          Tab, Space, Profile, Window models; persistence (GRDB); session restore
  WebEngine/            WKWebView factory, TabLifecycle (live/sleeping/archived), navigation, prefetch, snapshots
  Shields/              ad/tracker blocking, cookie banners, clean links, HTTPS-only, fingerprint, per-site settings, stats
  Extensions/           WKWebExtensionController per profile, Chrome Web Store installer, updates, toolbar/popup UI
  DesignSystem/         glass/solid materials, colors, typography, spring presets, motion settings
  Shell/                window chrome, sidebar, compact tabs, command bar, split view, peek, mini windows, gestures
  Onboarding/  Settings/  Import/
  Features/             Reader, DarkMode, Translate, Media (PiP/audio), Boosts, Bangs, Screenshot,
                        Notes, FocusMode, WebApps, Downloads, Passwords, ActivityMonitor, AI, LinkRouting
Tools/                  filter-list compiler, benchmark harness, extension compatibility runner
docs/
```

### Key technical approaches
- **Tabs and RAM**
  - Each live tab runs a WebKit content process. A sleeping tab destroys its `WKWebView` and keeps `interactionState` (history and scroll) plus a compressed snapshot image, so waking shows the snapshot instantly and then restores.
  - A `DispatchSource` memory-pressure source makes tabs sleep sooner when memory is tight.
  - Tabs that are playing audio, in a call, or holding unsaved form text never sleep.
  - Session restore loads metadata only. A tab loads its page when you select it.
- **Speed**
  - Window to interactive in under 250 ms on launch.
  - Shields cut page bytes heavily.
  - Hovering a link injects `<link rel=preconnect>`, so DNS, TCP and TLS are warm before the click.
  - High-confidence command-bar suggestions pre-render in a hidden web view that is swapped in on Enter.
  - Prefetch turns itself off in Low Power Mode, under memory pressure, or on metered networks.
  - We rely on WebKit's back/forward cache, and use speculation rules where WebKit supports them.
- **Spaces and profiles:** an isolated profile is a `WKWebsiteDataStore(forIdentifier:)` with its own extension controller. Shared Spaces use the default store.
- **Extensions**
  - Each extension loads through `WKWebExtension` and `WKWebExtensionContext`, and we implement `WKWebExtensionTab` and `WKWebExtensionWindow` on our models.
  - Chrome Web Store installs: a user script on chromewebstore.google.com replaces "Add to Chrome" with our button. We then download the CRX from Google's update endpoint, verify the CRX3 signature, unpack it and load it.
  - Updates are checked in the background on the same endpoint.
  - Permission prompts, toolbar buttons and popups are native.
  - A `chrome.*` shim fills small API gaps.
- **Ad, tracker and cookie blocking**
  - Filter lists are compiled into `WKContentRuleList`: EasyList, EasyPrivacy, uBO lists, Peter Lowe's and annoyance lists, split to stay under the ~150k-rule limit per list. Compiled rules run inside WebKit's network process with near-zero RAM.
  - Cosmetic filters and scriptlets run as user scripts in an isolated content world.
  - Lists are converted by our own Tools script (no GPL converter in the app). A GitHub Action rebuilds them weekly and publishes them as release assets. The app downloads updates, so no server is needed.
  - Cookie banners: autoconsent clicks "reject all", with EasyList Cookie as a cosmetic fallback.
  - Clean links: tracking parameters are stripped in `decidePolicyFor` and when copying links.
  - Safety: HTTPS-only upgrade with a fallback page, and WebKit's built-in fraudulent-site warnings.
  - Stats track trackers blocked, MB saved and time saved.
- **Built-in passwords:** Keychain internet-password items with Touch ID access control, plus a form-detection autofill script in an isolated world. CSV import from other browsers.
- **Translation and AI**
  - Translation uses Apple's Translation framework (macOS 15+) on text nodes extracted from the page.
  - AI uses the FoundationModels framework behind `#available(macOS 26)`. It is only loaded when you invoke it.

## Onboarding (extensive, skippable, live preview on every step, re-runnable from Settings)
1. Welcome with two immediately available actions.
   - **Start Browsing** is the primary action. One click opens the existing new-tab view with the command bar focused and the default settings applied. Mark initial setup complete so the welcome screen stays dismissed on relaunch.
   - **Customize Aeris** opens the guided setup below, with live layout and motion previews. Both paths keep the full setup available in Settings.
   - People who choose Start Browsing get one dismissible tip later, offering to import from their old browser and set Aeris as default, since those are the two setup steps that matter most.
2. Import: auto-detect installed browsers (Chromium family including Brave, Edge, Vivaldi, Opera, Dia and others; Arc; Safari; Firefox and Zen; Orion). Pick bookmarks, history, open tabs, extensions, or passwords from a CSV.
3. Layout: sidebar left/right or compact top/bottom.
4. Look: Space colors and gradients, glass versus Lightweight Mode (with the RAM saved shown), light/dark/auto.
5. Motion: Calm / Default / Snappy / Off, with a preview.
6. Spaces: create Spaces, choose icons and colors, isolate profiles.
7. Privacy: blocking level Off/Standard/Strict, cookie banners, trackers and fingerprinting, clean links, HTTPS-only.
8. Performance: tab sleep timer, prefetch level, auto-archive period, with a live RAM estimate.
9. Search engine and bangs.
10. Extensions: reinstall detected Chrome extensions, plus recommended picks.
11. Passwords: built-in, extension, or both.
12. Features à la carte: anything left off never loads.
13. Shortcuts: Arc, Chrome or Safari preset, or custom.
14. Default browser and link routing rules.
15. Interactive tour.

## Things you may be missing (I'll plan for them)
- **Apple Developer Program ($99/yr).** It's required to sign and notarize the app. It's also needed to request Apple's browser entitlement for passkeys/WebAuthn (`com.apple.developer.web-browser.public-key-credential`). Apply early, because approval takes time.
- **The classics:** private windows, find in page, zoom per site, print and PDF viewing (native in WebKit), autofill for addresses, spellcheck, site permissions, web notifications, reopen closed tab, tab search, full customizable keyboard shortcuts, and accessibility (VoiceOver and full keyboard navigation).
- **Paperwork:** a privacy policy, opt-in crash reporting (MetricKit, no third-party SDK), and a decision on a business model.

## Honest caveats
- **Raw rendering speed:** the engine is the same as Safari's, so we can't out-render Safari on a cold page. We can beat it and other browsers on perceived load (prediction plus blocking), launch time, tab switching and RAM. The benchmark harness will measure this honestly.
- **Extension coverage:** most Chrome extensions will work, but not all. DevTools panels, `chrome.debugger`, some `identity` and offscreen-document flows are unsupported, and the compatibility matrix will track each one.
- **Hard limits:** YouTube ad blocking is an ongoing arms race. Fingerprinting protection is limited to what script-level defenses can do without breaking sites.
- **Per-tab RAM numbers** in the Activity Monitor need a WebKit internal API. It will be isolated behind a fallback that shows totals.

## Documentation for working with ChatGPT
- `AGENTS.md`: read by ChatGPT/Codex. Covers project rules, build commands, module map, coding conventions and the "update the docs" checklist.
- `CLAUDE.md`: points to AGENTS.md.
- `docs/HANDOFF.md`: current state, what's in progress, next steps and known issues. Updated at the end of every work session by whichever AI made changes.
- `docs/ARCHITECTURE.md`, `docs/DECISIONS.md` (dated decision log), `docs/ROADMAP.md` (phase checkboxes), `docs/PERFORMANCE.md` (budgets and benchmark history), `docs/EXTENSIONS-COMPAT.md`.
- `CHANGELOG.md` in Keep a Changelog format.
- `git init` with small, conventional commits and a tag per milestone.

## Roadmap (each phase ends with a build you can run and test)
0. **Foundation:** move `Wisp-Plan.md` (ChatGPT's saved copy) into `docs/PLAN.md` as the single shared plan, then set up the repo, docs, XcodeGen project, packages, design system and motion presets, build/run scripts.
1. **Core browser:** window, tabs, sidebar left/right and compact top/bottom, command bar, navigation, history (FTS), bookmarks/favorites/pinned, session restore, find, zoom, downloads, private windows, default browser.
   - **Back to Last Tab.** Tap Control-Tab to return to the previously used tab in the window. Hold Control after pressing Tab to see open tabs in most-recently-used order. Further Tab presses move the selection, and releasing Control activates it. This is the default in the Arc and Safari shortcut presets. The Chrome preset keeps Control-Tab as "next tab in order", and the choice is in Settings.
   - **Switch to Already Open.** When the typed address matches an open tab, offer “Switch to Tab” in the command bar. Selecting it focuses the existing tab and its window. Limit results to the current profile and browsing mode. Once Spaces ship in phase 4, show the Space name beside each match and switch to that Space on selection.
2. **Speed and RAM:** tab sleep with snapshots, memory pressure handling, lazy restore, preconnect and pre-render, benchmark harness, performance budgets.
3. **Shields:** ad, tracker and cookie blocking, clean links, HTTPS-only, safe browsing, per-site panel, stats.
4. **Spaces and navigation:** Spaces and profiles, gestures, auto-archive, split view, peek, mini windows, link routing, tab overview.
   - **Drag tabs into Split View.** Drag an open tab from the sidebar or compact tab strip onto the left or right edge of another page. Preview the proposed split while hovering. Dropping places the dragged tab on that side and keeps the current page on the other. Escape cancels the drag and preserves the layout.
5. **Extensions:** extension controller, Chrome Web Store install and updates, popups and permissions, testing with password managers, Grammarly, Notion, Honey/Rakuten, Vimium and others.
6. **Onboarding, Settings and Import.**
7. **Features:** reader, dark mode, translation, PiP and audio control, boosts, bangs, screenshot and annotate, notes and clipboard, focus mode, web apps, built-in passwords, smart downloads, Activity Monitor, AI.
8. **Ship:** Developer ID signing, notarization, Sparkle, DMG, polish pass, accessibility audit.
9. **Later:** iCloud sync (CloudKit), then the iOS/iPadOS app on the shared core.

## Performance budgets (measured on your M1 / 8 GB)
- DMG under 15 MB.
- Cold launch to interactive under 250 ms.
- Browser UI process under 80 MB when idle.
- Command bar opens within one frame, and results over 100k history items come back in under 30 ms.
- Tab switch within one frame for live tabs; a sleeping tab shows its snapshot instantly.
- Animations hold the display refresh rate.
- Page load: median time to visually complete on a fixed list of 50 sites, compared with Safari, Chrome and Arc.

## Verification
- **Unit tests (Swift Testing)** for:
  - tab lifecycle and sleep rules
  - filter-list conversion
  - URL cleaning
  - bang parsing
  - import parsers, against fixture files from each browser
  - CRX3 parsing and signature checks
  - Keychain wrapper
- **UI tests** for onboarding and core tab flows.
  - Visit A, B, then C. Two quick Control-Tab actions should take you to B and back to C. From C, hold Control and press Tab twice, then release to select A.
  - Type the address of a tab open in another window and select “Switch to Tab.” Verify that the original tab gains focus and the tab count stays the same. Repeat across Spaces once available, and check that private and other-profile tabs are absent from regular-window results.
  - Drag a tab to each split edge from both tab layouts. Verify that the preview matches the final pane order, both original tabs remain open, and cancelling leaves the original layout intact.
- **First-launch acceptance check:** With fresh app data, choose Start Browsing, type a URL immediately, and open it. Relaunch and confirm the welcome screen stays dismissed. Open guided setup from Settings. In a second fresh run, choose Customize Aeris and verify that layout and motion previews work before finishing setup.
- **`Tools/bench` harness:** launch time, RAM of the app plus WebKit processes for 1, 10 and 50 tabs, and page-load timing across the site list. Results are logged to `docs/PERFORMANCE.md` each phase.
- **Extension compatibility runner:** loads each target extension and runs smoke checks. A manual checklist covers the rest.
- **End of each phase:** build with `xcodebuild`, launch the app, check it visually by screenshot, then hand it to you to test, with notes in `HANDOFF.md`.
