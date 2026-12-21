# AGENTS.md — rules for every AI working on Wisp (ChatGPT/Codex, Claude, others)

Wisp is a native macOS browser built on the system WebKit (`WKWebView`), aiming for Arc-level polish with
minimal RAM and download size. Two AIs work on this repo, so **the docs are the shared memory**. Read them
before changing code and update them before you finish.

## Start of every session
1. Read `docs/HANDOFF.md` (current state, what's in progress, next steps).
2. Skim `docs/ROADMAP.md` for the active phase and `docs/DECISIONS.md` for settled decisions.
3. Don't re-litigate a decision in `DECISIONS.md` silently. If you disagree, add a new dated entry explaining why.

## End of every session (the "update the docs" checklist)
- [ ] `docs/HANDOFF.md`: rewrite "Current state", "In progress", "Next steps", "Known issues". Sign it with the date and the AI name.
- [ ] `CHANGELOG.md`: add user-visible changes under `## [Unreleased]`.
- [ ] `docs/ROADMAP.md`: tick finished items.
- [ ] `docs/DECISIONS.md`: add an entry for any non-obvious choice (what, why, alternatives rejected).
- [ ] `docs/PERFORMANCE.md`: add numbers if you changed anything on a hot path (launch, tab switch, memory).
- [ ] Build passes (`scripts/build.sh`) and tests pass (`scripts/test.sh`).
- [ ] Commit with a conventional message (`feat:`, `fix:`, `docs:`, `perf:`, `refactor:`, `test:`, `chore:`).

## Build & run (macOS only, Xcode 26+ / Swift 6)
```bash
scripts/bootstrap.sh   # installs XcodeGen if missing, generates Wisp.xcodeproj (git-ignored)
scripts/build.sh       # Debug build → build/Aeris-Debug.zip (or pass Release)
scripts/run.sh         # build + launch until quit, then discard the temporary app
scripts/test.sh        # swift test for the WispKit package (all test targets)
scripts/test-cleanup.sh # isolated regression checks for build and release cleanup
scripts/release.sh     # signed, notarized DMG → build/release (setup in docs/RELEASING.md)
scripts/make-dmg.sh    # just the DMG and its window, from an existing Wisp.app
Tools/bench/run.sh     # Release benchmark: launch, memory at 1/10/50 tabs, tab switch, page load → PERFORMANCE.md
```
`Wisp.xcodeproj` is **generated** from `project.yml`. Never edit the .xcodeproj by hand. Edit `project.yml` and re-run bootstrap.

Use the scripts above for automatic cleanup. For one-off render, preview, packaging or test work, use a private temporary directory with cleanup on exit. Pass temporary paths to Xcode (`-derivedDataPath`) and SwiftPM (`--scratch-path`). Never sweep `build/` or all ignored files. This checkout also holds original renderer sources, textures and a preferences backup there. Leave `/Applications/Aeris.app` and profiles alone unless an install or profile change was requested.

If you're in a Linux sandbox (e.g. Codex cloud), you can't build. Keep changes small, follow existing
patterns exactly, and say in HANDOFF.md that the change is unbuilt so the next session verifies it.

## Stock build

The app uses the source allowlist in `Packages/Package.swift` and the `StockShell` entry point. The full WispKit package is for the exporter, legacy implementation and tests. See `docs/MODS.md` before adding optional features. Keep mod payloads out of Wisp.app and run `scripts/check-stock.sh` after packaging.

## Module map (`Packages/WispKit`)
| Module | Owns | May import |
|---|---|---|
| `BrowserCore` | Pure models & logic: tabs, tab store, settings, session, URL input, command suggestions, history/bookmarks database (`Library/`), filter-list conversion, scriptlet index, link cleaning, HTTPS-only decisions and stats, who owns tracking sites, what a page tried to load and each site's security level (`Shields/`), per-site camera, microphone and location answers (`Permissions/`), Spaces and the Space swipe tracker, password logic (`Passwords/`: site matching, CSV import/export, strength, generator, verification codes, reading leaked-password answers), power tools' logic (`Bangs/`, `Boosts/` incl. calm presets, `MiniPlayer/` (now playing, cover colors), `Focus/` incl. daily site limits, `Notes/` incl. clipboard history, `WebApps/`: naming, scope, badge counts, `SideApps/`: docked sites), everyday helpers' logic (`Conveniences/`, `Coursework/`: citations and due dates, `InlineAnswers/`, highlights in `Notes/`, page-text policy in `Library/`), page watch (`Watch/`), ideas you know (`Ideas/`: what counts as an idea, the library of ones you've met, what's new on a page), Claude in the chat (`Assistant/Claude/`: what it's sent, reading its answer; running Claude Code is `Features/Assistant/Claude/`), the discreet card for chat and notes (`Discreet/`), the assistant's orb (`Assistant/Orb/`: its steps, motion and place), Rewind (`Rewind/`: which moments to keep, their database, taking private data out of page states), memory budget and battery saver (`Performance/`), Clean up's picks and wording, and Clean your soul's site list and wholesome pages, which sites to forget when closed (`Cleaner/`), the panic button's settings (`Panic/`), proxies per Space: reading pasted addresses and wording Test results (`Proxy/`), the Touch ID lock's rules (`Lock/`), Proton VPN's profile picking, status, wording, location parsing and update-feed reading (`VPN/`; the SystemConfiguration side and the installer are `Shell/VPN/`), built-in mods' catalog, settings, per-site CSS and sound synthesis, Spotify themes from Spicetify color schemes, the Spicetify Marketplace catalog and class-name translation (`Mods/Spicetify/`), and Wisp's features as the store's tools (`Mods/`). **No AppKit/SwiftUI/WebKit.** It will be shared with iOS later. | Foundation, CoreGraphics, CryptoKit (verification codes only), SQLite3 (system) |
| `DesignSystem` | Theme, surfaces (glass/material/solid), motion presets, small reusable controls, the brand in `Brand/` (mark, type, palette, wind-line motif, empty state; see DECISIONS.md "Brand") | SwiftUI, AppKit, BrowserCore |
| `WebEngine` | Everything `WKWebView`: profiles/configuration (incl. applying Shields per web view, and each profile's proxy), Shields' page scripts (cosmetic hiding, scriptlets, cookie pop-ups), each site's security level, HTTPS-only, Global Privacy Control, per-tab controller, favicons, downloads, measuring and clearing website data (`WebsiteDataCleaner`) | WebKit, AppKit, BrowserCore, Network (proxies) |
| `Extensions` | Chrome extensions: `ExtensionsService` (install, load, update, permissions; owns the lazy `WKWebExtensionController`), CRX3 signature checks (`CRXPackage`), safe unpacking (`ExtensionArchive`). Store/registry/permission wording logic is in `BrowserCore/Extensions/` | WebKit, AppKit, CryptoKit, Security, BrowserCore |
| `Shields` | Filter-list download/compile (`ShieldsUpdater`, run in a helper process by `ShieldsHelper`) and the app-side `ShieldsService` | WebKit, Foundation, BrowserCore |
| `Import` | Reading other browsers' bookmarks, history, open tabs and extensions (`BrowserDetector`, `BrowserImporter`, per-format readers). Returns plain values; never writes to the other browser | Foundation, SQLite3 (system), BrowserCore |
| `Features/*` (`Reader`, `DarkMode`, `PageTranslation`, `Screenshots`, `MediaControls`, `Passwords`, `Boosts`, `Notes`, `WebApps`, `MiniPlayer`, `PageMemory`, `Coursework`, `LiveText`, `Mods`) | One module per page or power tool, in `Sources/Features/<Name>`. Each is only touched when its feature is on and used. Bundled JS lives in the module's `Resources/` (loaded lazily from `Bundle.module`). On/off switches and pure settings (`BrowserFeature`, `DarkPagesPolicy`, `ReaderStyle`) are in `BrowserCore/Features/`. `Passwords` also owns the encrypted vault, its Keychain key, the Touch ID check and the leaked-password lookup (the only request to Have I Been Pwned, sent when the user asks). `WebApps` writes web apps (copies of `WebAppRunner.app`) to ~/Applications. `MiniPlayer` reads Spotify's broadcast and controls it with Apple Events. `PageMemory` (typed text, reading spots, highlights, page text, marks on ideas you know) also CryptoKit, Security, LocalAuthentication; `Coursework` also EventKit; `LiveText` also VisionKit and Vision; `Mods` (page-style script, an `AVAudioEngine` player for browser and keyboard sounds, an `NSSound` loop for ambience) also AVFAudio and AudioToolbox | WebKit, AppKit, SwiftUI, BrowserCore, DesignSystem, WebEngine (never Shell or each other); `Passwords` also CryptoKit, Security, LocalAuthentication |
| `Shell` | App delegate, menus, windows, all screens (sidebar, compact bar, command bar, Wisp's in-window pages in `AppPages/` (Settings, History, Activity Monitor, Clean up and the Clean your soul sheet in `Cleaner/`, Archived tabs, Rewind, About), the panic cover in `Panic/`, forgetting sites when closed in `Forget/`, the Touch ID lock in `Lock/`, proxies per Space (Keychain, Settings section, editor) in `Proxy/`, security per site in `Hardening/`, the Mods menu and its controller in `Mods/`, Settings panes in `Settings/`, setup in `Onboarding/` and `Setup/`, import UI in `Import/`, page tools glue in `PageTools/`) | everything above |
| `WebAppRuntime` | The code inside each web app (a site as its own Dock app): window, menus, badge, popups, downloads. Runs in its own process, never inside Wisp | AppKit, WebKit, BrowserCore |
| App target (`App/`) | Only `main.swift`, Info.plist, assets | Shell |
| `WebAppRunner` target (`App/WebAppRunner/`) | Only `main.swift`: the template app Wisp copies for each web app (embedded at Wisp.app/Contents/Helpers) | WebAppRuntime |

Future modules (see `docs/ARCHITECTURE.md`): more `Features/*` (downloads, Activity Monitor, AI).

## Hard rules
- **Lightweight first.** Every feature must cost ~0 RAM when turned off. Create objects lazily, never at launch. No new dependency without a `DECISIONS.md` entry. Current allow-list: Sparkle 2. (History uses the system SQLite library, not GRDB; see DECISIONS.md.)
- **No WebKit private API** unless it's isolated behind a runtime `responds(to:)` check with a safe fallback, and logged in DECISIONS.md.
- **Swift 6 strict concurrency.** UI and WebKit types are `@MainActor`. Don't silence errors with `@unchecked Sendable` or `nonisolated(unsafe)` without a comment explaining why it's safe.
- **Animations go through `withMotion(settings.motion) { … }`** (DesignSystem) so the user's Calm/Default/Snappy/Off setting and macOS Reduce Motion are respected. Never hard-code `withAnimation(.spring…)` in features.
- **Surfaces go through `.wispSurface(…)`**. It picks Liquid Glass (macOS 26+), a material (macOS 15), or a solid color (Lightweight Mode).
- Deployment target is **macOS 15.4** (the first version with `WKWebExtension`). Gate newer APIs with `#available`.
- Name SwiftUI-colliding types with a prefix (`BrowserTab`, not `Tab`, because SwiftUI has `Tab`).
- Pure logic goes in `BrowserCore` with Swift Testing tests in `Tests/BrowserCoreTests`. WebKit behavior (injected scripts, controller paths) can be tested with real off-screen `WKWebView`s in `Tests/WebEngineTests`.
- Don't put personal data (names, emails) in code, commits or docs.

## Style
- Small files, one main type each. Doc comment on every public type explaining *why* it exists.
- Prefer value types in BrowserCore. Use `@Observable` classes for UI state.
- User-facing copy is short, friendly and sentence case.
