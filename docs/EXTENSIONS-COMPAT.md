# Extension compatibility matrix

Phase 5. Fill in as extensions are tested (installed from the Chrome Web Store with "Add to Wisp", no sign-ins). Status: ✅ works · 🟡 partial · ❌ broken · ⏳ untested.

| Extension | Category | Status | Missing APIs / notes |
|---|---|---|---|
| 1Password | Passwords | ⏳ | |
| Bitwarden | Passwords | 🟡 | 2026.11.0, checked in a WebKit test (no sign-in). Its background stopped at startup because it looks for "Safari" or "Chrome" in the user agent; extension pages now carry Wisp's Safari suffix, and it loads. It logs that system notifications aren't supported (WebKit has no `chrome.notifications`). Not yet tried in the app: popup, filling, the desktop app link (needs native messaging) |
| Dashlane | Passwords | ⏳ | |
| Grammarly | Writing | ⏳ | |
| Notion Web Clipper | Productivity | ⏳ | |
| Todoist | Productivity | ⏳ | |
| Raindrop.io | Productivity | ⏳ | |
| Honey | Shopping | ⏳ | |
| Rakuten | Shopping | ⏳ | |
| Capital One Shopping | Shopping | ⏳ | |
| Vimium | Power tools | ✅ | 2.4.2. Link hints (`f`) work in the app. Its background used to fail at startup (it listens to `webNavigation.onHistoryStateUpdated`, which WebKit lacks), so the keys did nothing; the compatibility shim fixed it. Vomnibar's bookmark, history and session results can't work (WebKit has no such APIs). On pages that focus a field when they load (Wikipedia's search) press Escape first |
| JSON Formatter | Dev | ✅ | 0.10.2. Formats JSON, Raw/Parsed works, storage works. On pages with a strict CSP (api.github.com sends `default-src 'none'`) the tree shows unstyled: WebKit applies the page's CSP to `<style>` elements content scripts add (Safari does the same) |
| Wappalyzer | Dev | ⏳ | |
| React Developer Tools | Dev | ⏳ | DevTools panels are unsupported in WebKit (it uses Safari's Web Inspector) |
| Dark Reader | Appearance | ✅ | 4.9.x. Darkens open pages right after install, opens its welcome tab (`tabs.create`), popup opens from its toolbar button, works on restored tabs after relaunch. Popup controls not yet tried by hand. Wisp will also have a built-in dark mode |
| uBlock Origin Lite | Blocking | 🟡 | 2026.11.24, checked in a WebKit test: loads with no errors, has its popup. Not yet tried in the app. Not needed with Shields |

## Wisp-side checks (2026-11-29)
- ✅ Store page shows "Add to Wisp"; download, CRX3 check and unpack work for real packages; the install sheet
  lists access in plain words; the chip changes to "In Wisp".
- ✅ Extensions load at launch before session restore; restored tabs get content scripts.
- ✅ Puzzle menu lists extensions; pin/unpin puts the button in the address pill.
- ✅ Popup from a pinned button (Dark Reader).
- ✅ Popup from the puzzle menu (runs after the menu has closed).
- ✅ Settings ▸ Extensions lists them; the on/off switch works and updates the toolbar; "Check for updates" runs.
- ⏳ By hand: clicks inside popups, the More (…) menu in Settings (options, private windows, remove). Remove and
  private windows are covered by WebKit tests.
- ⏳ In the app: uBlock Origin Lite and Bitwarden (both load cleanly in WebKit tests with the real store packages).

## Compatibility shim
WebKit leaves out a few Chrome events. An extension whose background adds a listener to one when it starts
throws, and its whole background fails to load. Store packages get `_wisp_compat.js` run first in their
background, which adds do-nothing versions of the missing events (`ExtensionCompatShim` lists them). To see
why an extension's background fails, read `WKWebExtensionContext.errors` (or inspect it in Safari's Develop
menu; contexts are inspectable).

Extensions' own pages (background, popups, options) also send Wisp's Safari user-agent suffix, like tabs.
Extensions that check which browser they're in (Bitwarden) otherwise find neither Safari nor Chrome.
