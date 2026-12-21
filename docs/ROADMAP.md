# Roadmap

Full detail in `docs/PLAN.md`. Tick items as they land. Each phase ends with a build the owner can run and test.

## Stock browser and downloads · 2026-12-21
- [x] Install verified GitHub updates on request and hand open tabs and windows to the replacement app.
- [x] Check GitHub releases, offer new Mac builds and show What’s New in the app.
- [x] Consolidate the public source and downloads on Preview 4 and retire the earlier preview catalogs.
- [x] Animate Soar with independent feather movement in setup, the full reveal and new tabs. Respect Motion and Reduce Motion.
- [x] Install and publish Preview 4 and verify the public ZIP and all 80 package downloads.
- [x] Install and publish Preview 3 and verify the public ZIP and all 80 package downloads.
- [x] Use the approved white Soar wing on Air blue for the Mac icon and stock browser badges.
- [x] Draw an air-inspired symbol in Icon Composer and check its appearance variants and Dock sizes.
- [x] Prototype the Aeris monogram in Icon Composer and verify Mac appearance variants and small sizes.
- [x] Clean up build, run, benchmark and test files automatically. Keep release outputs separate from temporary apps.
- [x] Install the universal Aeris app and publish Preview 2 with verified public downloads for all 80 packages.
- [x] Rename the Mac app and interface to Aeris while keeping Wisp profiles and mod identifiers.
- [x] Verify the signed universal preview ZIP and all 18 native package signatures.
- [x] Ship a separate minimal app target with no bundled tool packages or first-run movie.
- [x] Offer optional Spaces, Shields and Passwords during setup. Allow skipping all three.
- [x] Generate 80 independent assets, pin downloads to the app catalog, recommend locally and remove files on uninstall.
- [x] Exercise package installation, corruption, repair, removal and live WebKit page cleanup.
- [x] Publish Preview 1 and verify signed-out access to the browser and all 80 packages.
- [ ] Finish migrating earlier features, advanced tools and locked Spaces. See [preview coverage](MODS.md).
- [ ] Verify real Bitwarden and uBlock Origin Lite workflows on supported WebKit versions.
- [ ] Notarize and verify downloads on a second Mac.

## Phase 0 — Foundation
- [x] Repo, AGENTS.md / CLAUDE.md, docs, changelog
- [x] XcodeGen project, WispKit package (BrowserCore, DesignSystem, WebEngine, Shell)
- [x] Design system: theme, glass/material/solid surfaces, motion presets (Calm/Default/Snappy/Off + Reduce Motion)
- [x] Build/run/test scripts

## Phase 1 — Core browser
_Items marked (untested) are built but haven't been tried by hand yet. See HANDOFF.md._
- [x] Window with transparent titlebar, Arc-style rounded content card
- [x] Tabs: new, close, reopen closed, duplicate, pin, select by number, next/previous
- [x] Layouts: sidebar left/right, compact top/bottom (switch live from View ▸ Tab Layout or Settings) (untested)
- [x] Command bar: open URL / search / Switch to Tab (across windows, same profile and mode)
- [x] Back to Last Tab (Control-Tab, recently-used switcher with hold overlay) (untested)
- [x] Navigation: back/forward/reload/stop, swipe gestures, pinch zoom, ⌘+/⌘-/⌘0
- [x] Find in page (untested)
- [x] Downloads (to ~/Downloads, Dock bounce, quarantine)
- [x] Private windows (untested)
- [x] Session restore (lazy: pages load when selected)
- [x] Favicons with disk cache
- [x] Popups / OAuth, JS alerts, file upload, crash recovery, error page (untested)
- [x] Default browser registration + Settings button (untested)
- [x] Minimal Settings window (layout, motion, Lightweight Mode, search engine, Control-Tab)
- [x] History with full-text search (system SQLite FTS5) feeding the command bar, inline autocomplete, History window (⌘Y), Clear History
- [x] Bookmarks (⌘D), Bookmarks/History menus, favorites grid (sidebar + compact bar)
- [x] Drag to reorder tabs; drag tabs between pinned and regular; drag tabs onto favorites (compact bar untested)
- [x] Downloads panel UI (progress ring, reveal, open, cancel, drag out)
- [x] Search suggestions from the engine (opt-in, privacy) (untested)
- [x] App icon: the Breeze mark as an Icon Composer `.icon` (`Tools/make-icon.swift`), plus the brand identity (type, palette, motif) across the app

## Phase 2 — Speed & RAM
- [x] Tab sleep (snapshot + interactionState) with adaptive timer, awake budget and memory pressure; busy pages stay awake
- [x] Preconnect on hover; pre-render top command-bar suggestion (opt-in), paused by Low Power / Low Data / memory pressure
- [x] Preconnect while typing (top result or search engine) and on hovering a sleeping tab; sleep snapshots on disk; smaller awake budget
- [x] Site-specific hiding matched by address (~13 ms faster loads); mini player animated by Core Animation (no window redraws while music plays)
- [ ] Find the remaining ~8–10 ms before a navigation starts vs Search (inside WebKit's page process; see DECISIONS 2026-12-07)
- [x] `Tools/bench` harness + first numbers in PERFORMANCE.md
- [x] Prepare sleep snapshots on hover and stage them asynchronously before mounting a waking tab
- [x] Opt-in predictive tab wake on sustained hover, with power, network and privacy gates
- [x] Page memory limits per Space and inactive Space priority under the app budget
- [x] Energy indicators from sustained CPU use with shared-process disclosure
- [x] Automatic Lightweight Mode at low charge and in Low Power Mode
- [x] Live and session performance trends and measured memory change after manual sleep
- [x] Reproducible local browsing workload and first Wisp measurements
- [ ] Repeat on machines with Chrome and Arc installed and compare Release builds
- [ ] Later: page-load comparison vs Safari/Chrome/Arc on the 50-site list (after Shields)

## Phase 3 — Shields
- [x] Timed camera, microphone and supported location access with early revocation in Privacy Center
- [x] Window-only privacy receipts with individual recording and clearing controls for extension activity
- [x] New Temporary Identity with a separate ephemeral WebKit store and extensions excluded
- [x] Clipboard read and write notices for standard web clipboard API calls
- [x] Local log of site permission requests and tab operations WebKit exposes to Wisp
- [x] Everyday and Strict presets plus temporary browsing in its own window
- [x] Protected sites excluded from Wisp screenshots, tab previews, Rewind captures and assistant context
- [x] Content-rule-list ad/tracker blocking, cosmetic filters, list updater (Standard / Strict, helper process, per-page generic hiding)
- [x] Clean links (tracking parameters stripped on open and in Copy Link)
- [x] Cookie banners, first pass: EasyList Cookie (hiding + consent-script blocking)
- [x] Cookie banners, second pass: "reject all" clicking for ~25 consent platforms (`ConsentRejectScript`)
- [x] Scriptlets (uBO `+js`): our own library of 30, injected per site in the page world (`ShieldsScriptlets`)
- [x] HTTPS-only with a fallback page, plus a fraud-warnings (Safe Browsing) setting
- [x] Per-site panel (Shields button: blocked count, off for this site)
- [x] Stats (lifetime blocked, most-blocked sites) and a per-site list editor in Settings
- [x] "Data saved" estimate (on the weekly privacy card)
- [x] YouTube ads: fetch/XHR response scriptlets, uBO's `trusted-*` ones (from uBO's lists only), Quick fixes, YouTube's rules on Standard (2026-12-07)
- [x] Follow `!#include` in filter lists (uBO's yearly files) (2026-12-08)
- [x] Global Privacy Control: WebKit's own on macOS 27, a page script before that (2026-12-16)
- [x] Site permissions: camera, microphone and (macOS 27) location, Always or Never per site, in the Shields panel and Settings (2026-12-16)
- [x] In-app check of site permissions: camera page and a map (2026-12-17; the Shields pop-up rows not yet)
- [x] Forget a site when its last tab closes: cookies, site data, cache, History and Rewind (2026-12-17)
- [x] In-app check of Forget when closed: cookie and History gone after closing the tab (2026-12-17)
- [x] Touch ID lock for Spaces and private windows (2026-12-17)
- [x] Who's tracking this page: blocked trackers by company in the Shields panel (2026-12-17)
- [x] In-app check of Who's tracking this page on a real news site (cnn.com, 2026-12-17)
- [x] Leaked password check with Have I Been Pwned's k-anonymity range lookup (2026-12-17)
- [x] In-app check of the leaked password check with the user's own vault (2026-12-17), plus a Leaked/Weak/Reused filter
- [x] A proxy per Space: SOCKS5, HTTP, HTTPS or Tor Browser, per own-cookie Space plus one shared (2026-12-17)
- [x] In-app check of a proxy per Space with a local SOCKS5 proxy (2026-12-17)
- [ ] Try a proxy per Space with Tor Browser and a real HTTP/HTTPS proxy
- [x] Security per site: Standard, Hardened or Lockdown, from the shield or Settings (2026-12-17)
- [x] In-app check of security per site (2026-12-17)
- [x] In-app check of the Touch ID lock: Touch ID prompt, Lock Now, locked after quitting, Settings (2026-12-17; the Mac locking and the timer not yet)
- [ ] Later: scriptlets in iframes; HTML filters (`##^`)

## Phase 4 — Spaces & navigation
- [x] Copy Link with a customizable shortcut and copy confirmation
- [x] Manual tab renaming from the Window menu, keyboard shortcut and tab menu
- [x] Per-tab emoji or letter and color, preserved across reopen and restore
- [x] One-click close of idle duplicate tabs
- [x] Sort regular tabs by domain, creation date or measured page memory
- [x] Schedule direct downloads per Space, cancel and resume after restart
- [x] Search loaded tab contents in Show All Tabs and include indexed sleeping pages when enabled
- [x] Copy selected tabs as a bulleted list or Markdown
- [x] Recover recently closed windows, including folders, splits, selection and window layout
- [x] Search and customize Wisp menu shortcuts, including numbered tabs and Spaces
- [x] Calculator with per-window history in the View menu and address bar
- [x] Space export and import with Canvas, Live Tabs, study data, workflows and tasks
- [x] Open a link to the left or right of the clicked pane
- [x] Estimated reading time on article tabs
- [x] Choose built-in right-click actions in the View menu
- [x] Spaces with optional isolated profiles (own cookies and logins), switch by click, ⌃1–9, ⌘⌥←/→ and sidebar swipe; move tabs between Spaces; per-Space colors
- [x] Auto-archive (12 h / 1 day / 1 week / 30 days / never), with History ▸ Archived Tabs
- [x] Split view (incl. drag a tab to a page edge, with a preview; Escape cancels the drag)
- [x] Peek (⇧-click, and pinned tabs' links to other sites)
- [x] Mini windows (links from other apps, optional; ⌘O moves the page into a tab)
- [x] Link routing (site → Space rules; default new tab or mini window)
- [x] Tab overview (⇧⌘\ thumbnail grid with search)
- [x] Tab folders (pinned or regular, rename in place, collapse, drag in and out, delete keeping or closing tabs; saved per Space) and tab multi-select (⌘-click, ⇧-click, act on all, drag together)
- [x] Tidy Tabs sorts into a folder per topic
- [ ] In-app check of tab folders and multi-select (see HANDOFF)

## Phase 5 — Extensions
- [x] One app-wide `WKWebExtensionController`, created only when an extension is on
- [x] Chrome Web Store install ("Add to Wisp", CRX3 signature check) and daily updates
- [x] Toolbar buttons, badges, popups, permission prompts, keyboard commands
- [x] Settings ▸ Extensions (on/off, private windows, pin, options, remove, load unpacked)
- [x] In-app check with real extensions and the compatibility matrix (`docs/EXTENSIONS-COMPAT.md`)
- [ ] Extensions' page context-menu items, native messaging

## Phase 6 — Onboarding, Settings, Import
- [x] Welcome screen: "Start browsing" (one click, then a one-time setup tip) or "Customize Wisp"
- [x] Setup steps with live preview: import, layout, look, motion, Spaces, privacy, speed and memory (with a memory estimate), search, extensions (imported and recommended), default browser and link routing, tour
- [x] Setup can be run again from Settings ▸ General
- [x] Settings window like System Settings: sidebar of sections and a search field that finds any setting
- [x] Import module: auto-detect Chrome-family browsers, Arc, Firefox/Zen, Safari and Orion; bookmarks (with folders), history, open tabs (Arc Spaces and pinned tabs; Chrome session files, best effort) and extensions (reinstalled from the Chrome Web Store)
- [x] Safari: ask for Full Disk Access, or import an exported bookmarks file
- [x] Light, dark or automatic appearance
- [x] Bookmark folders as submenus in the Bookmarks menu
- [x] Features à la carte (setup's Page tools step and Settings ▸ Features)
- [x] Passwords step (phase 7 batch 2)
- [x] Shortcut presets (phase 7 batch 4)
- [x] Import passwords from a CSV (phase 7 batch 2)
## Phase 7 — Features (reader, dark mode, translate, PiP, boosts, bangs, screenshot, notes, focus, web apps, passwords, downloads, activity monitor, AI)
- [x] Live Tabs per Space with text picker, sidebar readings and management page (2026-12-20)
- [x] Canvas per Space with pan, zoom, move, resize, notes, interactive web cards, screenshots, images and videos (2026-12-20)
- [x] Independent, concurrent website previews on Canvas and a shared stop control (2026-12-20)
Batch 1, page tools:
- [x] On/off switch per feature (Settings ▸ Features and setup); a feature that's off hides its menus and buttons and loads nothing
- [x] Reader (Readability.js): font, size and colors, ⇧⌘R, address-bar button on article pages
- [x] Dark mode for websites (Dark Reader engine): off, always, or with the Mac; off per site
- [x] Translate pages on device (Apple Translation), with "Show original"
- [x] Screenshots: area (⇧⌘2), visible area, full page, then mark up (pen, highlighter, arrow, box, text), copy, save, share
- [x] Sound in tabs: speaker on tabs that play sound, mute per tab; picture in picture
Batch 2, passwords:
- [x] Encrypted vault (key in the Keychain), Touch ID before every fill
- [x] Autofill menu under sign-in fields, offer to save or update after sign-in, never for a site
- [x] Strong password suggestions, weak and reused warnings
- [x] Verification codes (TOTP) from a setup key or otpauth link, filled into code fields
- [x] CSV import (Chrome, Safari, Firefox, 1Password, Bitwarden, LastPass) and export
- [x] Settings ▸ Passwords and a setup step
- [x] Autofill on two live demo forms in WebKit with disposable input (2026-12-20)
- [ ] End-to-end Touch ID, save and update in the signed browser
Batch 3, power tools:
- [x] Bangs: ~80 built in plus your own, in the command bar (unknown bangs search as plain text)
- [x] Boosts: zap (click to hide), font, width, colors and custom CSS per site; no custom JavaScript
- [x] Focus mode: page-only window with a timer, distracting sites blocked with "Open anyway"
- [x] Web apps as real Dock apps (copies of a small runner app), with badges, popups and downloads
- [x] Notes per site and a scratchpad; clipboard history (opt-in, memory only) in notes and the command bar
- [x] Settings ▸ Power tools and a setup step
- [x] In-app check of batch 3 (fixed an extension window crash and two web app install bugs)
Batch 4, system:
- [x] Shortcut presets (Arc, Chrome, Safari) and changing any menu shortcut; setup step and Settings ▸ Shortcuts
- [x] Downloads list kept across launches (not private ones), Try Again, Window ▸ Downloads
- [x] Activity Monitor: memory and CPU per tab (guarded private WebKit call, totals as fallback), sleep and close
- [x] On-device assistant (opt-in, macOS 26+): summarize, ask about the page, ask from the command bar, tidy tabs, download names
- [x] In-app check of batch 4
- [x] Assistant modes: each assistant feature off, when asked, or automatic; tab names (typed or assistant-made)
- [x] In-app check of assistant modes
Polish pass (after the brand):
- [x] Retina shortcut icons with page-provided alternatives, vector rendering, multi-size ICO selection and cache upgrades (2026-12-20)
- [x] Day and night lake wallpaper, responsive shortcuts, compact Sage statistics and smaller start-page widgets (2026-12-20)
- [x] Optional full sidebar expansion on hover
- [x] Same-site tab islands in the full sidebar and horizontal tab bars
- [x] Interactive hover previews with scrolling and media controls
- [x] Optional window color from the current website
- [x] Custom start page with wallpaper and movable calendar, daily tasks, recent pages and city weather
- [x] Directional transitions on tab switches
- [x] Drop text on Notes, links on Spaces and images on Downloads
- [x] Zen Mode with controls at the edges
- [x] Rearrange or hide individual sections and controls in the full sidebar
- [x] Airy white default theme (Breeze), light and dark
- [x] Address bar: at most 3 buttons beside the address
- [x] Sidebar slides in when the pointer reaches the edge; toggle beside the traffic lights
- [x] Resizable sidebar (drag its edge; the slide-in sidebar matches)
- [x] Wisp's own toolbar, sidebar and Space icons; colored Settings section icons
- [x] New-tab start page: clock, greeting, search, tinted site tiles
- [x] Animated setup (moving backdrop, welcome intro, step transitions), respecting motion settings
- [x] Render a shorter route through the valley at normal playback speed with gentler turns.
- [x] Shorten the first flight to 15 seconds while preserving the sky pan and cloud reveal.
- [x] Reveal new and restored browser windows through the clearing cloud at the end of setup.
- [x] Enlarge the first flight and fade it smoothly into the desktop through setup and the cloud exit.
- [x] Play the full 4K intro offline after the DMG is ejected and switch to the signed movie-free app after setup.
- [x] First launch in 4K with an animated sky, wingbeats and wind during setup, then a bank into the cloud over Wisp.
- [x] Replace the first-run wind overlay with a skippable 20-second alpine flight ending with a slow tilt to the sky (2026-12-19)
- [x] Speed fixes from the hot-path audit (tab switch, session save, command bar, translation, favicons)
- [ ] Re-run `Tools/bench` and check the polish pass in the running app
Everyday tools (reasons to switch):
- [x] Memory budget with a sidebar gauge (oldest background tabs sleep when over)
- [x] Battery saver: sooner sleep and no autoplay on battery, with a battery-saved estimate
- [x] Page watch: pick part of a page, checked hourly in a hidden page, notification on change
- [x] Compare tabs with the on-device assistant
- [x] Assistant actions: tabs, Spaces, navigation and page clicks/typing/scrolling, planned with tool calling and run after approval
- [x] Assistant control matching and text entry on a live Selenium form without submitting (2026-12-20)
- [ ] End-to-end model-driven actions and permission prompts
- [x] ChatGPT in assistant chat and page summaries through the user's Codex CLI, including a live reply in an off-screen panel
- [x] The assistant as an orb in the page's corner: ask, watch it think, and get the answer out of it
- [ ] In-app check of the orb with a real mouse
- [x] Pick Claude or Apple Intelligence in the chat (Claude through the user's Claude Code and plan)
- [x] Discreet chat and notes (small, see-through card over the page)
- [ ] Try a real Claude answer in the app (needs `claude auth login`)
- [x] Assistant actions that read several pages first ("find the cheapest of these and pin it"), with review before pinning
- [x] Cross-tab questions, Markdown briefs with linked sources and two-page text differences
- [x] Ask about Canvas, Live Tabs and selected text or graph labels
- [x] Describe a history item, review duplicate research in Tidy Tabs and save per-Space workflows for ⌘T
- [x] Assistant memory: the chat remembers itself (recap when the context fills), and opt-in Memory about you across chats
- [x] Daily site limits in Focus, with the wind blow-away
- [x] Calm presets for big sites (boost gallery)
- [x] Weekly privacy card (shareable image)
- [x] Handoff to iPhone (system web browsing activity)
- [ ] In-app check of the everyday tools (see HANDOFF)
- [x] Spotify mini player (Simple, Vinyl, Aura looks)
- [x] Per-tab volume: speaker menu presets and a sound mixer
- [ ] In-app check of the Spotify mini player with Spotify playing
Study tools:
- [x] Student Desk assignment dashboard with deadlines, notes, progress and related tabs
- [x] Research binder for selected tabs and highlights from multiple sites
- [x] Automatic APA, MLA and Chicago bibliographies with editable metadata and export
- [x] Assignment study sessions with related tabs, timer, Focus and notes
- [x] Knowledge map connecting concepts via their source pages
- [x] Practice questions from selected readings and quotes
- [x] PDF workstation with side-by-side documents, ink, highlights, bookmarks and local text and handwriting search
- [x] Equation selection, graphing, calculation and worked steps
- [x] Quiz me on this page: flashcards and quizzes from the page, per-Space decks with spaced repetition
- [x] Explain simply: right-click a selection, plainer words and terms in a Wisp card
- [x] Lecture mode: time-stamped video notes, per-site speed, transcripts (captions, YouTube)
- [x] Study sessions: Pomodoro on top of Focus, sidebar ring, weekly summary, school hours for site limits
- [ ] In-app check of the study tools (see HANDOFF)
Rewind:
- [x] First version: timeline, going back, single tabs, return to now (2026-12-15)
- [ ] In-app check of Rewind (see HANDOFF)
- [x] Take sent forms out of `session.json` too (2026-12-15)
Ideas you know (the selling point, see DECISIONS 2026-12-15):
- [x] First version: known ideas underlined with a card, new ones counted and stepped through (2026-12-15)
- [ ] In-app check of ideas you know (see HANDOFF)
- [x] Review a due card right where its idea comes up
- [ ] A map per Space of what's solid, fading or missing
Places and discovery:
- [x] Places: Study, Dev and Everyday per Space, paper looks (lined, graph, plain), the normal selection pill (the highlighter selection and edge divider tabs were removed)
- [x] Place start pages: Study "Today" desk, Dev desk (local servers, repos, docs), place voice
- [x] Places step in setup and a place picker in the Space editor and menu
- [x] Find any tool with "/" and words in the command bar; one-time tool suggestions; first-use hints
- [x] Search lists tools that are off and turns them on
- [x] One Tools menu in place of the quick menu and quick settings
- [x] Pin tools to the top of the Tools menu
- [x] Every tool's switch on one page, Settings ▸ Tools
- [x] Marketing copy and positioning (`docs/MARKETING.md`)
- [ ] In-app check of Places (see HANDOFF)
Wisp's own controls everywhere (`docs/UI-AUDIT.md`):
- [x] DesignSystem: switch and checkbox styles, buttons, fields, search field, menu picker, radio group, stepper,
      progress, forms, list rows, sheets and dialogs, alerts for AppKit code, tooltips, action menus, focus ring
- [x] Settings, app pages, setup, import, sheets, alerts, panels and in-page error pages moved over; brand accent asset
- [x] In-app check of Settings, a menu card, a sheet and a dialog (2026-11-30)
- [ ] In-app check of tooltips, focus rings, light mode, page dialogs, onboarding (see HANDOFF)
- [x] Wisp right-click menus, page menus and drop-downs, share menu, color well, camera/mic asks (2026-12-01)
- [ ] In-app check of right-click menus (needs a real right-click)
- [x] Drag to reorder in Settings ▸ Spaces, with keyboard and VoiceOver move actions (2026-12-20)
- [x] Quick menu: study and developer tools in one card at the top of the window (⌥⌘T) (2026-12-01)
- [ ] In-app check of the quick menu's shortcut, the tab bar's button and the corner card (needs Wisp in front)
- [x] Quiet chrome: Spaces-only bottom bar, ink accent, calm Space header, quiet address pill, favorites as big buttons that fill the row,
      mini player only with a song (2026-12-07)
- [ ] In-app check of quiet chrome's hover fade, light mode and the Settings Connect row (see HANDOFF)
- [x] Wisp's video window: the tab's page floats with its player filling it; macOS picture in picture as a setting (2026-12-07)
- [ ] In-app check of the video window on YouTube, Vimeo and a site with its own player (see HANDOFF)
- [x] Side apps: Opera-style bar of docked sites, each opening in a panel beside the page (2026-12-07)
- [ ] In-app check of side apps (bar, panel, badges, resize, both sidebar sides; see HANDOFF)
- [x] Clean up: Opera-style cleaner for cache, cookies, site data, history and the downloads list (2026-12-07)
- [x] In-app check of Clean up (sizes, picks, range, a cache clean, the sign-out prompt; see HANDOFF for what is left)
- [x] Clean your soul: forget chosen sites in History with wholesome pages in their place, and a wholesome refill for Clear History and Clean up (2026-12-07)
- [x] Panic button (⌃⌘P, F12 in one click) with an onboarding step for its key (2026-12-07)
- [x] Proton VPN from Wisp: status, switch, turn on at launch or for private windows (2026-12-07)
- [x] Proton VPN shield (green on, red off) in the sidebar's bottom row and the compact bar, with a panel showing where you're connected (2026-12-07)
- [x] Connection card that slides in with the place you connected to (2026-12-07)
- [x] Install Proton VPN from Wisp (Proton's feed, signature and code-signing checks), after setup and from the Mods store (2026-12-07)
- [x] Extensions and the VPN off the address pill; pinned extensions in the sidebar's bottom row (2026-12-07)
- [x] Mods (Opera GX-style, built in): page styles, filters, browser and keyboard sounds, ambience, in a Mods menu (2026-12-07)
- [x] Mods store, App Store layout: sidebar, Discover (banner, collections, shelves), category grids, product pages, Get/Uninstall, Listen, Installed (2026-12-07)
- [x] Mods store, livelier: moving pictures per mod, spotlight, picks, soundboard, sideways shelves, try-it product pages (2026-12-15)
- [ ] In-app check of Mods (the store page, menu ticks, each filter and style on real sites, every sound, ambience pausing; see HANDOFF)
- [x] Spotify themes from Spicetify color schemes, plus importing a Spicetify theme's color.ini and user.css (2026-12-08)
- [x] Styled Spotify themes: Turntable, Retrowave, Terminal, Floating (2026-12-12)
- [x] Spicetify Marketplace on the Spotify themes page: themes and snippets from GitHub, class names translated for the web player (2026-12-12)
- [ ] In-app check of Spotify themes (signed in, a song playing, the import panel, a real Spicetify theme folder)
- [x] In-app check of switching Proton VPN on and off from Wisp (2026-12-07; it stayed off, no on-demand reconnect)
- [ ] In-app check of the connection card, and of installing Proton VPN on a Mac without it (after setup, from the Mods store)
Everyday helpers (each with its own switch):
- [x] Link peek by long-press, ⌘↩ to keep as a tab
- [x] Auto picture in picture on tab switch; one sound at a time
- [x] Typed text put back after a crash, close or reload (encrypted, 24 h)
- [x] Reading positions ("Continue from 40%")
- [x] Highlights that stick (H, page menu), Notes ▸ Highlights
- [x] "Where did I read that?" (page words in FTS5; command bar and History)
- [x] Cite this page (APA, MLA, Chicago)
- [x] Due-date catcher (Reminders or Calendar, sidebar countdown)
- [x] Text in images and paused videos (Live Text)
- [x] Inline answers: time zones, units, currency
- [x] In-app check of the everyday helpers (see HANDOFF; the sidebar countdown after Add, History's page-words section and the Settings rows weren't seen live)
## Phase 8 — Ship (Developer ID, notarization, Sparkle, DMG, accessibility audit)
- [x] Hardened-runtime entitlements for camera, microphone and location (Wisp and the web-app template)
- [x] `scripts/release.sh`: Release build, Developer ID signing inside out, notarize + staple app and DMG (docs/RELEASING.md)
- [ ] First real notarized build (needs the Developer ID Application certificate and the `wisp-notary` login)
- [x] Prevent restored pages from launching apps and block Safari link handlers (2026-12-20)
- [x] Command bar dismisses password suggestions and blocks late replies
- [x] Rewind checks displaced tabs for edits and offers Open beside
- [x] Release-only Sparkle integration, update archive and appcast generation
- [ ] Production feed, production signing key and installed N → N+1 update
- [x] Optional passkey provisioning profile check and signing path
- [x] Live WebKit checks for autofill, extension injection and assistant entry
- [x] Release benchmark with 1, 10 and 50 tabs (2026-12-20)
- [x] Light and dark app pages and Settings, key commands and modal Escape checks
- [ ] Account, hardware and external application acceptance checks
- [ ] Passkeys entitlement (asked for from Apple). Until then sites are told passkeys aren't available (`PasskeyFallbackScript`)
- [x] Accessibility review of keyboard paths, command suggestions, dialogs, board controls and Spaces (docs/UI-AUDIT.md)
- [ ] VoiceOver and Full Keyboard Access walkthrough on device
## Phase 9 — iCloud sync, iOS/iPadOS
