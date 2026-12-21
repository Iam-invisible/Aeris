# Architecture

The full product plan is in `docs/PLAN.md`. This file describes how the code is organized **today**, and
where future pieces will go.

The Aeris app ships from `StockShell.WispApp.run()` and `Packages/Package.swift`. See [Mods](MODS.md) for the shipping module boundaries. Internal Wisp identifiers and profile paths remain stable across the rename.

## Full developer shell
```
App (main.swift) ──► Shell.WispApp.run()
                       │
                       ▼
                AppController (NSApplicationDelegate)
                 ├─ SettingsStore (BrowserCore)         one per app, UserDefaults JSON
                 ├─ SessionFile   (BrowserCore)         ~/Library/Application Support/Wisp/session.json
                 ├─ key monitor (Control-Tab switcher) + scroll monitor (Space swipe)
                 ├─ spaceProfiles [Space id: WebProfile]  isolated Spaces' own data stores, made lazily
                 └─ [BrowserWindowController]           one per window
                        └─ BrowserWindowModel (@Observable)
                             ├─ spaceID + [Space id: TabStore] (BrowserCore)  tabs per Space; `store` = current Space's
                             ├─ CommandBarModel / FindModel
                             ├─ profile (computed)      WebProfile (WebEngine) for the current Space, or the private one
                             └─ [UUID: TabWebController] (WebEngine) created lazily, owns one WKWebView
```

## Why this shape
- **The AppKit window, SwiftUI chrome, AppKit web views.** SwiftUI draws the sidebar, compact bar, command bar
  and overlays. Web views are added and removed directly by `WebContainerView`, so SwiftUI never diffs or
  re-creates a `WKWebView`. Switching tabs is a plain subview swap and takes one frame.
- **Lazy everything.** A restored tab is just a `BrowserTab` model with a URL and an archived `interactionState`.
  Its `TabWebController` and `WKWebView` (and therefore its WebContent process, the expensive part) are only
  created when the tab is first shown. A new tab opens the command bar without loading any page, so it costs no web process.
- **BrowserCore is platform-free** (Foundation + CoreGraphics only), so the iOS app can reuse it later.

## Key flows
- **Typing in the command bar:** `CommandTextField` → `BrowserWindowModel.commandSuggestions` →
  `CommandSuggestionBuilder` (pure). An exact match to an open tab (in any window of the same profile and mode) puts
  "Switch to Tab" first. Otherwise the first row is Open URL or Search.
- **Control-Tab:** `AppController` installs a local `NSEvent` monitor. Control-Tab starts a `TabSwitcherState`
  over `TabStore.recentOrder`, more presses advance it, and releasing Control commits the selection. The overlay
  only appears if Control is held longer than 180 ms, so a quick tap never flashes the UI.
- **Spaces:** definitions are `BrowserSettings.spaces` (`BrowserCore/Space.swift`). Switching sets
  `BrowserWindowModel.spaceID` inside `withMotion`; the sidebar's tab list (`SpaceTabList`) is keyed by it and slides
  in from the side you're moving toward, and the window tint follows `WispTheme.space(color)`. A tab's controller is created
  with its own Space's profile (`profile(forSpace:)`), and links or popups from a tab stay in that tab's Space.
  Deleting a Space goes through `AppController.confirmDelete` (all windows, then the data store).
- **Popups / target=_blank / OAuth:** `TabWebController` (WKUIDelegate) asks the window model for a new tab
  built with **WebKit's provided configuration**, which keeps `window.opener` working for sign-in popups.
- **Downloads:** non-displayable responses become `WKDownload`s. `DownloadManager` saves them to ~/Downloads and
  bounces the Dock's Downloads stack. Files are quarantined via `LSFileQuarantineEnabled`.
- **History & bookmarks:** `BrowserCore/Library/LibraryDatabase` is an actor over the system SQLite
  (`Library.sqlite`, WAL). `pages` + an FTS5 index (`pages_fts`, kept in sync by triggers) and `bookmarks`.
  `HistoryRanker` re-ranks FTS hits by recency × visits × typed count, with boosts for host/title prefixes.
  One-letter queries skip FTS and walk the host index newest-first, because "s" matches almost every row.
  `Shell/Library` is the app-wide `@Observable` front: it records visits off the main thread, keeps bookmarks in
  memory, and feeds the command bar, the History window (⌘Y) and the History/Bookmarks menus. Private windows never record.
- **Command bar sources:** each keystroke cancels the previous query task, searches history (limit 12), computes
  inline autocomplete (`InlineAutocomplete`) and, only if the setting is on and the window isn't private, fetches
  engine suggestions after a 120 ms debounce through an ephemeral, cookie-less `URLSession`.
- **Favorites:** bookmarks with `isFavorite`. `FavoritesGrid` (sidebar) and icon chips (compact bar). Clicking
  jumps to an open tab for that site or opens one. Order is a `Double` position, so a move rewrites one row.
- **Drag to reorder:** `.onDrag` records `draggingTabID` / `draggingFavoriteID` on the window model; drop delegates
  move items live in `dropEntered`. SwiftUI has no drag-ended callback, so a small loop clears the drag state when
  `NSEvent.pressedMouseButtons` reaches 0. Dragged tabs carry their URL, so they can be dropped on favorites or other apps.
- **Downloads panel:** `DownloadManager` is `@Observable` with `DownloadItem`s (in memory only). Progress is polled
  every 250 ms only while something downloads. A new tab whose first navigation became a download closes itself.
- **Tab sleep:** `Shell/TabSleepCoordinator` (owned by `AppController`) runs a pass every ~60 s and on memory
  pressure. It gathers every window's background tabs with live web views, asks `TabSleepPolicy` which to sleep,
  and calls `BrowserWindowModel.sleepTab`, which skips busy pages (`TabWebController.isBusy`) and re-checks the
  tab isn't selected after the async snapshot. A sleeping tab has `isSleeping` (dimmed in the tab list) and a
  `sleepSnapshot`; selecting it creates a new web view from the archived `interactionState`, and `ContentCard`
  shows the snapshot over the page (`isWaking`) until it finishes loading.
- **System conditions:** `Shell/SystemMonitor` publishes `SystemConditions` (memory pressure, Low Power Mode, expensive/constrained network). Tab sleep and prefetch read it, and memory-pressure rises trigger an immediate sleep pass and drop pre-renders.
- **Preconnect:** `WebEngine/PreconnectScript` is installed per profile by `AppController.applyPrefetch(to:)` when `PrefetchPolicy.allowsPreconnect` says so. It's re-evaluated via Observation whenever the setting or conditions change, and takes effect on the next page load.
- **Pre-render:** while the command bar is open in new-tab mode, `BrowserWindowModel.updatePrerender()` asks `PrefetchPolicy.prerenderCandidate` about the top row. `Prerenderer` loads that page in a hidden `TabWebController` (`isPrerender`, no delegate, no history). If the user picks it, `perform` takes it before closing the bar and `adopt` inserts it as a new tab.
- **Benchmark mode:** `Shell/Benchmark/BenchmarkRunner`, started by `AppController` only when `WISP_BENCH_OUTPUT` is set. `ProcessMetrics` reads footprints with `task_info`/`proc_pid_rusage`. `Tools/bench/run.sh` builds Release, serves local pages, runs the app and prints rows for PERFORMANCE.md.
- **Shields:** `AppController` turns settings into wanted list groups (`FilterListCatalog.wantedGroups`) and
  calls `ShieldsService.configure`. The service looks up already-compiled lists in
  `~/Library/Application Support/Wisp/Shields/compiled` (memory-mapped, ~1 ms) plus the generic-hiding index
  JSON, hands them to every `WebProfile` (`setShieldsRules`), and if lists are missing or due (4 days) runs
  `ShieldsHelper.runOutOfProcess`: the app's executable relaunched with `--wisp-shields-helper`, which runs
  `ShieldsUpdater` (download with ETag/Last-Modified → `ContentBlockerListBuilder` → `WKContentRuleListStore`
  compile → `state.json`) and exits. Each web view has its own content controller; before every main-frame
  navigation `TabWebController` cleans tracking parameters (`LinkCleaner`) and calls
  `WebProfile.applyShields(for:to:)`, which adds or removes the lists for that site. `ShieldsCosmeticScript`
  asks `CosmeticHidingHandler` for generic hiding CSS matching the page's classes/ids. Blocked requests are
  counted into `BrowserTab.blockedCount` (reset on commit) and shown by `ShieldsButton`, and reported to
  `ShieldsStatsStore` through `WebProfile.onBlockedRequest` (not in private windows). `applyShields` also swaps in
  that site's scriptlets (`ScriptletIndex` → `ShieldsScriptlets` page-world script). Shields-only scripts
  (cosmetic hiding, `ConsentRejectScript`) are installed only in controllers with Shields on.
- **HTTPS-only:** `TabWebController` keeps an `HTTPSOnlyState`; in `decidePolicyFor` a main-frame `http://`
  load becomes `https://`, and failures/downgrades show `showHTTPFallback` (continue link
  `wisp-internal://continue-http/<token>` → `WebProfile.httpAllowedHosts`).
- **Extensions:** `ExtensionsService` (module `Extensions`) owns the registry and, once an extension is on,
  the app's single `WKWebExtensionController`. Creating it sets `WebProfile.extensionController` (every new
  web view gets it) and makes `Shell/Extensions/ExtensionBridge`, the controller's delegate. The bridge hands
  WebKit `ExtensionWindow`/`ExtensionTab` adapters (one per window/tab, looked up by id, never holding a web
  view), shows popups and permission prompts, and turns window changes into tab events: each
  `BrowserWindowModel.onTabsChange` marks the window, and on the next run-loop turn `ExtensionTabChanges`
  compares snapshots. Installing from the store: `ExtensionStoreChip` → `BrowserWindowModel.installExtension`
  → download → `CRXPackage` verify → `ExtensionArchive.unpack` (ditto, no links) → `ExtensionInstallSheet` →
  `finishInstall` moves it to `Extensions/<id>/<version>/` and loads it.
  Loading a store package first writes `ExtensionCompatShim` into its background (no-op stand-ins for
  Chrome events WebKit lacks); extension pages get Aeris's Safari user-agent suffix.
- **Session:** window models report changes; `AppController` debounces a save by 1 s and also saves on quit.

## Where future pieces go
| Phase | Module | Notes |
|---|---|---|
| 3 | `Shields` (exists) | Done. Later: scriptlets in iframes, `trusted-*` scriptlets, HTML filters |
| 4 | `BrowserCore` + `Shell` | Done: Spaces, auto-archive, split view, Peek, mini windows, link routing, tab overview |
| 5 | `Extensions` (exists) | Done: one app-wide controller, store installs, popups, permissions. Later: page context-menu items, `chrome.tabs.duplicate`, native messaging |
| 6 | `Import` (exists) + `Shell/Onboarding`, `Shell/Settings` | Done: setup, System Settings-style Settings with search, import from other browsers. Later: password CSV import |
| 7 | `Features/*` | Batch 1 done: `Reader`, `DarkMode`, `PageTranslation`, `Screenshots`, `MediaControls`, each switched on or off in Settings ▸ Tools (`BrowserFeature`). Batch 2 done: `Passwords` (encrypted vault with its key in the Keychain, autofill script in its own content world, Touch ID gate, suggestions panel, save prompt; logic in `BrowserCore/Passwords/`; Settings ▸ Passwords and a setup step in Shell). Shell's `PageTools/` connects them to windows through `TabWebControllerDelegate`'s page hooks (commit, finish, web view created, torn down). Batch 3 done: bangs (`BrowserCore/Bangs`, command bar rows), `Boosts` (one page script carrying each site's CSS, plus `ZapScript`), focus mode (`WebEngine/FocusBlocking` checked per main-frame navigation; Shell's `FocusLayout`), `Notes` (notes file, in-memory `ClipboardWatcher`), `WebApps` (installer and icon) with the separate `WebAppRuntime` module and `WebAppRunner` app target. Shell's `PowerTools/` holds the shared `PowerTools` object, the side panel and the sheets. Next: downloads, Activity Monitor, AI |
