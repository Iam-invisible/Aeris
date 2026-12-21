# Performance budgets & measurements

### One-click update and restart · 2026-12-21
The signed universal ZIP is 3,933,326 bytes, up 105,670 bytes from the manual updater. The install path runs only after a click. A separate test downloaded, hashed and extracted the previous GitHub archive in 3.36 seconds. The local relaunch fixture restored 9 tabs across 3 windows. Ordinary startup reads the restart environment key and skips the transfer when absent. No new launch latency benchmark was run.

### Aeris GitHub checks · 2026-12-21
The signed universal ZIP grew from 3,722,589 to 3,827,656 bytes. The app waits five seconds after a regular window gains focus before considering an automatic request. Successful checks are spaced at least six hours apart for the same version. A failed automatic check backs off for 15 minutes. No network request runs on the launch path. A live check of the Preview 4 feed in the isolated stock test took 0.61 seconds. Launch time was not benchmarked.

### Aeris Preview 4 wingbeat · 2026-12-21
The signed universal ZIP measures 3,722,589 bytes. The welcome and new-tab badges share a 1.35 s animation at standard speed after a 100 ms delay. An isolated 192 pt SwiftUI hosting view sampled 19 times at 100 ms intervals produced 14 distinct frames at standard speed and one with Motion Off. No timer repeats after settling. These samples measure visible motion only. Launch and tab-switch latency were not measured.

### Preview 1 archive · 2026-12-21
Removing Release debug symbols and local build paths before signing reduced the universal app from 11 MB to 7.2 MB on disk. The ZIP is 4.4 MB. The 80 mod files and their 24,074-byte catalog are unchanged.

### Stock browser · 2026-12-21
Measured on the development Mac using `du -sh`. The previous Debug build was 87 MB. Stock Debug is 9.1 MB. Universal Release (arm64 and x86_64) measures 11 MB with a 24,074-byte catalog. The 80 separate universal packages total 12,462,561 bytes outside Wisp.app. These measurements are local builds and exclude the optional update framework. The stock build omits the onboarding movie as well as optional tools. No new launch or tab-switch timing was measured. The previous benchmark uses the earlier shell.

### External link guard · 2026-12-20
The Debug app measured 87 MB. A single normal relaunch with two tabs during test compilation took 2.47 s from the open command to a visible window, sampled every 150 ms. No Safari launch or activation occurred through the next 15 s. This includes Launch Services and scheduling. Use Tools/bench for comparable Release measurements. Only eligible external links look up a destination app. There is no startup polling in Wisp.

### Section 8 · 2026-12-20

Final universal Release app, Apple Development signed with Sparkle embedded and a disposable test feed. Benchmark mode skips the updater, history and session writes. Five launches and local generated pages on the same Mac, no parallel builds or tests. Wisp's existing session remained open. The runner excludes pre-existing WebKit helper PIDs. New unrelated helpers and system memory pressure can still affect this run. Tab switch times cover selection through layout and drawing. The app size includes both architectures and the updater, with no onboarding movie.

| Date | Build | Metric | Value | Notes |
|---|---|---|---|---|
| 2026-12-20 | Release, Tools/bench | App bundle size | 110M | |
| 2026-12-20 | Release, Tools/bench | Launch → first window (warm) | 502 ms | median of 5: 2932, 397, 995, 502, 367 |
| 2026-12-20 | Release, Tools/bench | UI process, idle, 1 window | 46.9 MB | |
| 2026-12-20 | Release, Tools/bench | 1 tab, all awake | UI 43.9 MB + WebKit 52.2 MB | 1 WebContent process, page load 874 ms median |
| 2026-12-20 | Release, Tools/bench | 10 tabs, all awake | UI 53.7 MB + WebKit 198.2 MB | 10 WebContent processes, page load 109.2 ms median, tab switch 3.3 ms median / 5.4 ms p95 |
| 2026-12-20 | Release, Tools/bench | 50 tabs, all awake | UI 89.3 MB + WebKit 938.9 MB | 50 WebContent processes, page load 168.4 ms median, tab switch 9.4 ms median / 11.4 ms p95 |
| 2026-12-20 | Release, Tools/bench | 50 tabs, background asleep | UI 91 MB + WebKit 54.2 MB | 1 WebContent process |

The 100,000-page search test saw 36.35 ms worst while Xcode was building. Without simultaneous compilation it measured 14.54 ms worst against the unchanged 30 ms budget. The new form probe runs only for a proposed Rewind or duplicate closure. The Debug build measured 87 MB.

### Everyday commands · 2026-12-20

Debug off-screen Swift check on this Mac. Sorting 500 synthetic tabs by domain once took 2.84 ms. Searching one locally simulated article for two words returned in 235 ms including the 220 ms input delay. Reader eligibility and reading time share one WebKit call. No content polling or new text index runs in the background. The Debug bundle measured 86 MB by the build script. These are single checks, not launch or battery benchmarks.

### Privacy Center · 2026-12-20

On this Mac in Debug, 10,000 protected-site checks against one matching subdomain took 5.00 ms total in an off-screen Swift test (one run). The empty set returns before parsing the host. Receipts cap at 200 events per window and there is no periodic permission poll. One cancellable task waits for the nearest grant expiry only while grants exist. The clipboard hook sends operation names only and coalesces repeated calls per frame and operation for 1.5 seconds. The Debug app measured 85 MB by the build script. No end-to-end launch or battery comparison was made.

### Performance and battery · 2026-12-20

Apple M1, macOS 27.3, Debug. [Reproduce the local workload](../Tools/bench/COMPARISON.md) with `python3 Tools/bench/compare.py --build Debug --browsers Wisp Chrome Arc`. One warmup and seven measured rounds. Numbers are elapsed DOM work and synchronous layout in milliseconds. The workload does not measure network loads, final frame presentation or battery life. The first attempt returned no timings and is excluded.

| Browser | Article reflow | Sort and redraw 650-row table | SVG gallery layout |
| --- | ---: | ---: | ---: |
| Wisp Debug median | 5 | 27 | 12 |
| Chrome | unavailable | unavailable | unavailable |
| Arc | unavailable | unavailable | unavailable |

- Wisp samples in run order were 6, 5, 5, 5, 6, 6, 5 for reading, 27, 29, 27, 25, 28, 26, 27 for grades and 12, 12, 12, 11, 12, 11, 12 for the gallery. Chrome and Arc were absent. No browser ranking or speedup claim.
- Off-screen Debug staging test, 30 reads of one 255,024-byte JPEG with a warm filesystem cache, including the hop back to the main actor. Median 0.10 ms, p95 1.59 ms. These numbers exclude JPEG decoding, web view creation and page loading. The live monitor saw 25,314,144 bytes on the synthetic article’s WebContent process. No launch or battery endurance measurement.
- No continuous process sampling unless the monitor is open (2 seconds), a limit is set or session history is enabled (60 seconds, existing sleep pass). Each retained series is limited to 120 samples. Power-source updates are event driven.
- The current 15-second offline film is 60,009,023 bytes, HEVC Main 10, 3840 × 2160 at 48 fps plus AAC. A 48-frame trial starting at 7 s using libx265 fast, 10-bit, 7.5 Mb/s, video only was about 902 KiB with all-channel SSIM 0.9593 versus the bundled frames. A full encode at that target plus the existing 192 kb/s audio would approach 14.4 MB before adding the browser. Retained the full-quality film.

### Student Desk · 2026-12-20
- No new launch service, tab observer or background indexing. A desk opens one assignment file per Space. Each quiz reads at most 6 sources sequentially with 5,400 characters per input and up to 12 questions total.
- PDF views are created on opening PDFs. Each scan processes one rendered page at a time per document. A two-page synthetic PDF with one printed heading on each page took 0.317 s to scan in one Debug test. Vision’s accurate recognizer failed on this machine, so this measurement covers printed text only. No launch, tab-switch or RSS benchmark was run.

### Assistant research · 2026-12-20
- The opt-in Apple Intelligence probe answered a six-laptop budget and battery question in 8.793 s in a Debug test. One run on synthetic text, including session setup. No general latency claim.
- Read at most 6 selected sources, with up to 60,000 characters from each web view. Share about 5,400 characters of body excerpts across them, plus titles and the question. Compare at most 600 passages per side for exact differences. History returns at most 100 visits. No additional web view, index or background model session. No launch or RSS benchmark.

### Start page icons · 2026-12-20
- A shortcut is 26 pt (52 px at 2×). New cached artwork is capped at 256 px per side, or 256 KiB of pixel storage for a square RGBA8 image. NSCache uses a 12 MiB cost limit and a 300-item count limit. Standard-path checks share in-flight work by origin and session, with a 24-hour cooldown when an icon is available and 10 minutes on a miss. A standard check has 3 candidates, 4 for Google Search. A tab checks up to 4 advertised or fallback URLs.
- In an isolated cache seeded with six example sites' previous icons, processing their advertised links through WebKit improved GitHub from 32 to 256 px, Instagram from 32 to 180 and YouTube from 48 to 144. Google Search improved from 32 to 192 with the same-origin branding path. Docs stayed at 256 and LinkedIn at 128. The six-icon AppKit check rendered at 1040 × 180 physical pixels for a 520 × 90 pt surface. These results depend on each site's current artwork and response. No RSS measurement.

### Start page lake · 2026-12-20
- One static SwiftUI Canvas with three distant ridges, four tree lines and 180 water highlights. No image bundle, display timer, network calls or web view for the scene. The heading updates once per minute. User wallpaper and Study or Dev paper skip the lake.
- Debug AppKit capture of the whole start page with six sample favorites in Lightweight Mode took 132 ms in light and 138 ms in dark at 1100 × 790 points, and 56 ms in light at 418 × 630. These are single off-screen bitmap captures after layout, including the drawing of text and controls. They do not measure interactive frame times, launch or RSS.

### Window and tab polish · 2026-12-20
- Debug Swift Testing on Apple silicon. Grouping 100 consecutive tabs from one site 200 times took 125–131 ms across two runs, about 0.62–0.66 ms per pass. Includes fixture creation once per run. This measures grouping only.
- In a 1250 × 820 off-screen window, switching to the start page retained the source WKWebView. Its preview measured 340 × 223 points. Capture starts after 600 ms of hover, waits about 600 ms between idle updates and checks for scroll input every 50 ms while open. It creates no second web view.
- No launch, RSS or end-to-end tab latency benchmark this pass.

### Concurrent Canvas websites · 2026-12-20
- Counted mounted WKWebViews in an isolated 1000 × 600 AppKit window with two website cards. The board opened with 0, then 1 and 2 as each preview started. Both remained mounted across a 1,200-point pan. Stopping one left 1. After restarting it, Stop all previews left 0. Reopening both and closing the board removed both views and cleared their navigation delegates.
- Each active website retains a controller and web view, including while off screen. Memory depends on page content. No RSS measurement or fixed website limit.

### Live Tabs and Canvas · 2026-12-20
- The sidebar makes a single asynchronous check for a Space's live.json on appearance. Without pins it starts zero polling loops or web views. Visible pins share one in-flight read per Space. The sidebar shows the latest three. A loaded tab is sampled about every 5 s, other pages are fetched about every 300 s, with a 1,800 s interval after three failures.
- The off-screen two-card fixture (note and website) used 360–412 bytes of JSON including viewport and positions. Image files are separate. The initial version limited each board to one active preview. Notes debounce writes by 350 ms and flush on exit. No launch or RSS comparison was run.

### Valley glide · 2026-12-20
- The 15 s film has 384 new frames and 336 retained frames. The 3840 × 2160 HEVC Main 10 file
  uses 60,009,023 bytes. The number of frames decoded and the live sky workload are unchanged.
- Sampled camera orientation at 48 fps for the first eight seconds. Peak rotation fell from
  132°/s to 22°/s. Maximum bank decreased from 22.4° to 13.6°. These are camera measurements,
  separate from app performance.
- Muted AppKit test on this Mac measured 15.18 s from the first positive player time to the live
  sky and 16.77 s including startup. This is a single run.

### Shorter first flight · 2026-12-20
- The 3840 × 2160 HEVC Main 10 film at 48 fps now has 720 frames over 15 s, down from 1,344
  over 28 s. The file is 59,866,132 bytes, saving 31,588,517 bytes per first-run copy.
- In a muted AppKit test the live sky appeared 16.25 s after starting, including player setup.
  Playback to the sky took 15.26 s from the first positive player time sample. A run during
  compilation and 4K decoding took 21.83 s including setup and exceeded the 19 s test budget.
- Only the opening film changed length. The 4.2 s cloud flight and 2.1 s Default reveal retain
  their previous timings. Normal launches still bypass the player.

### Cloud reveal · 2026-12-20
- After first layout the reveal takes 2.1 s in Default, 2.55 s in Calm and 1.55 s in Snappy. Browser
  opacity reaches 1 at 72% of the reveal (1.51 s in Default). The last wisps can clear over an interactive
  window. The isolated window test sampled opacity from 0 to 1 without reversals.
- Only the clearing phase adds three samples per pixel from the existing 64³ texture. There is no
  additional render target or browser screenshot. Normal launches do not allocate a CloudReveal or
  run its timer. GPU cost of the extra samples was not measured.

### Larger first flight · 2026-12-20
- The 1,680 × 1,050 pt test display now gets a 1,629 × 1,018 pt window. The live sky drew at
  3,258 × 2,036 pixels, about 26% more area than the previous window. The three 384 × 240 RGBA
  masks use 1,080 KiB before compositor overhead. There are two blur passes during the intro.
  GPU cost was not measured. Normal launches create no masks or filters.
- The full 28 s flight reached the moving sky, with the reveal callback 4.69 s after finishing
  setup. In river, welcome, tour and cloud captures, alpha at mid-height went from 0 at the edge
  to 255 at 11% of window width, with the same progression in each.

### Floating intro · 2026-12-20
- In the isolated AppKit run on a 1,680 × 1,050 pt display the window was 1,444 × 913 pt. The live
  sky drew at 2,888 × 1,826 pixels, down from 3,360 × 2,100 (25% fewer pixels). The two 384 × 240
  RGBA masks total 720 KiB before compositor overhead and are made once per intro. The compositor
  also runs a blur pass. GPU time for that pass was not measured.
- The 28 s film reached the moving sky and the reveal callback fired 4.67 s after finishing setup.
  A second test captured the window through the movie, welcome, tour and cloud. The left-edge alpha
  at mid-height went from 0 to 255 in all four captures. Normal launches create no canvas or filters.

### Drag-and-drop first launch · 2026-12-19
- Ad-hoc universal Release on an M1. The DMG measures 147 MiB. Wisp.app measures 209 MiB before
  setup and 92 MiB after replacement (`du -sk` reported 214,008 and 94,560 KiB). The difference
  includes the original film and a 30,859,056-byte compressed copy of the movie-free app.
- First run validates the movie off the main actor and plays it in place. This saves a 91,454,649-byte
  cache write. Replacement temporarily needs room for the unpacked app on the installation volume.
  After cleanup the normal launch path adds one file existence check and skips signature checks and extraction.

### Previous first-run storage · 2026-12-19
- The signed Debug build dropped from 162 MiB to 75 MiB. The installed bundle contains no MP4.
  Completing first run removed 91,454,649 bytes from the test playback cache. The live sky and audio
  still use 3,779,924 bytes. Installer size remains above budget. The user's installer is left alone.
- Staging and validation run off the main actor. Normal launches skip movie lookup, hashing and decoding.
  They enqueue a cleanup attempt after restoring the window. No network requests or recurring timers.
  The isolated run reached 28 s of playback in 29.30 s including startup. This is not a cold launch benchmark.

### Previous bundled film and live sky · 2026-12-19
- The 28 s HEVC Main 10 approach at 3840 × 2160 and 48 fps has 1,344 frames and uses 91,454,649 bytes
  with stereo AAC. Shader, textures and sounds add 3,779,924 bytes. Together they add 83,865,500 bytes
  over the 11,369,073-byte cut. The film alone exceeds the 15 MB distribution goal.
- The view targets 30 fps during setup and 60 fps for the 4.2 s bank and cloud entry. Isolated Metal
  rendering at 3360 × 2100 took about 6 ms per hover frame and 8 ms in vapor on the M1. These are GPU
  times only, excluding setup controls and window composition. The approach decoder releases once the
  sky draws. Normal launches create no flight renderer or audio players.
- Cold launch, peak app memory and compressed DMG size remain unmeasured.

Target machine: **M1, 8 GB RAM**. If a change makes a number worse, say so in HANDOFF.md.

## Budgets
| Metric | Budget |
|---|---|
| DMG size | < 15 MB |
| Cold launch → interactive window | < 250 ms |
| Browser (UI) process, idle, 1 window | < 80 MB |
| Command bar open | ≤ 1 frame |
| Command-bar results over 100k history items | < 30 ms |
| Tab switch (live tab) | ≤ 1 frame |
| Animations | hold the display refresh rate |
| Page load | beat Safari/Chrome/Arc on median time-to-visually-complete, 50-site list, shields on |

## How to measure
Run `Tools/bench/run.sh` (quit Wisp first). It builds Release, serves 50 generated pages from localhost,
launches Wisp in benchmark mode 6 times, and prints JSON plus rows for the table below. Launch times are
warm (the app was launched moments before); a true cold launch needs a reboot.

Quick manual checks:
- App size: `du -sh build/DerivedData/Build/Products/Release/Wisp.app`
- UI process memory: `footprint -p Wisp` (or `vmmap --summary $(pgrep -x Wisp)`)
- Web content processes: `ps -axo rss,comm | grep -i webcontent`

## Measurements
| Date | Build | Metric | Value | Notes |
|---|---|---|---|---|
| 2026-12-16 | Release, test window | Assistant orb, drifting | 85 M instructions/s (8–10% of one slow core) | 0 with the orb off, the window behind, Low Power Mode, Lightweight Mode or motion off. Count instructions: the percentage moves with the clock speed |
| 2026-12-16 | Release, test window | Assistant orb, thinking | 243 M instructions/s (18% of one slow core) | 60 frames a second, only until the answer |
| 2026-12-15 | Debug, tests | Session save: looking for forms | 16 ms per 100 tabs | 59 KB of page state each, off the main thread (quitting waits for it) |
| 2026-12-15 | Debug, tests | Rewind: keep / open one moment | ~5 ms / 0.3 ms | 50 tabs, in memory, off the main thread. 400 moments took about 3 MB with small made-up page states; real ones are bigger. The newest unsaved snapshot stays in memory |
| 2026-12-15 | Debug, tests | Ideas you know: scan of one page | 56 ms | ~40,000 words against 2,000 known ideas, M-series Mac, once, 0.6 s after load; no script or file read until you have cards, highlights or explained terms |
| 2026-11-29 | Release, phase 1 | App bundle size | 2.5 MB | `du -sh` of Wisp.app (not yet a DMG) |
| 2026-11-29 | Debug, phase 1 | UI process footprint, 1 tab (apple.com) | 49 MB | `footprint -p Wisp`; budget 80 MB |
| 2026-11-29 | `swift test` (debug) | History search, 100k pages, worst query | 18 ms | `searchIsFastWith100kPages`: "s" 1.5 ms, "sw" 17 ms, "gith" 18 ms, "recipe trav" 7 ms. Budget 30 ms. "s" was 55 ms before the host-prefix path. |
| 2026-11-29 | Debug, phase 2 | Web content memory, 4 awake tabs → 2 after sleep | 325 MB → 167 MB (4 → 2 processes) | Awake budget forced to 1 via `WispDebugTabSleepBudget`; webkit.org and swift.org slept, apple.com stayed awake (busy), wikipedia.org selected. Summed RSS of `com.apple.WebKit.WebContent`. |
| 2026-11-29 | Debug, phase 1 | App bundle size | 5.0 MB | Debug build with history/favorites/downloads; Release not re-measured |
| 2026-11-29 | Release, Tools/bench | App bundle size | 3.8 MB | |
| 2026-11-29 | Release, Tools/bench | Launch → first window (warm) | 236 ms | median of 5: 902 (first, colder), 283, 232, 224, 236. Budget 250 ms. |
| 2026-11-29 | Release, Tools/bench | UI process, idle, 1 window | 24.3 MB | budget 80 MB |
| 2026-11-29 | Release, Tools/bench | 1 tab | UI 34.4 MB + WebKit 44.5 MB | first page load 710 ms (includes starting WebKit's processes) |
| 2026-11-29 | Release, Tools/bench | 10 tabs, all awake | UI 40.3 MB + WebKit 195 MB | 10 WebContent processes; page load 101 ms median; tab switch 2.6 ms median / 8.4 ms p95 |
| 2026-11-29 | Release, Tools/bench | 50 tabs, all awake | UI 61.7 MB + WebKit 987 MB | 50 WebContent processes; page load 109 ms median; tab switch 7.2 ms median / 11 ms p95 |
| 2026-11-29 | Release, Tools/bench | 50 tabs, background asleep | UI 71.5 MB + WebKit 49 MB | 1 WebContent process. WebKit memory −95%. UI +10 MB holds the 49 sleep snapshots. |
| 2026-11-29 | Release, Tools/bench, Shields on (Standard + cookie banners) | App bundle size | 4.5 MB | +0.7 MB for Shields code; filter lists are downloaded, not bundled |
| 2026-11-29 | Release, Tools/bench, Shields on | Launch → first window (warm) | 212 ms | median of 5: 548, 214, 210, 209, 212. Compiled lists load in ~1 ms (memory-mapped), so no launch cost |
| 2026-11-29 | Release, Tools/bench, Shields on | UI process, idle, 1 window | 27.8 MB | +3.5 MB vs phase 2: the generic-hiding index (4.5 MB measured alone) |
| 2026-11-29 | Release, Tools/bench, Shields on | 1 tab | UI 41.4 MB + WebKit 51.6 MB | first page load 556 ms |
| 2026-11-29 | Release, Tools/bench, Shields on | 10 tabs, all awake | UI 48.3 MB + WebKit 191 MB | same WebKit memory as without Shields (195 MB); tab switch 2.5 / 8.4 ms |
| 2026-11-29 | Release, Tools/bench, Shields on | 50 tabs, all awake | UI 67.9 MB + WebKit 1043 MB | ~1.1 MB per tab more than without Shields (987 MB); tab switch 7.1 / 10.8 ms |
| 2026-11-29 | Release, Tools/bench, Shields on | 50 tabs, background asleep | UI 77.1 MB + WebKit 54 MB | UI is close to the 80 MB budget: snapshots (~10 MB) + Shields index |
| 2026-11-29 | Harness (Release), uBO Strict lists | Scriptlet index: 7,526 filters on 3,943 sites | 665 KB JSON, 26 ms decode, +1.2 MB in the app, ~5 µs lookup per navigation | Pages on sites without scriptlets get no script |
| 2026-12-08 | Harness (Debug), uBO Strict lists with `!#include` | Scriptlet index: 4,929 filters, 35,624 site pairs | 1.0 MB JSON, 3.5 MB live in the app (9.0 MB if stored per site), ~55 µs lookup on youtube.com (30 scriptlets) | Strict: 201k rules (163k before), helper build 14.1 s, compiled lists 71 MB on disk |
| 2026-11-29 | Harness (Release), uBO Strict + EasyList | Full conversion (blocking group) | 182 ms | Release build of the converter (the helper is Debug in dev builds) |
| 2026-11-29 | Harness, simple page, 5 tabs | Web process memory per tab: no Shields / request lists only / all lists as WebKit CSS | 10.5 / 10.5 / 20.9 MB | Why generic hiding moved out of WebKit (DECISIONS "Shields"). Generic list alone: +5 MB/tab each (EasyList, EasyList Cookie); site-specific lists: +0.3 MB |
| 2026-11-29 | Helper process (Debug) | Download + convert + compile Standard + cookie banners | ~12 s, ~440 MB peak RSS | In the short-lived helper; the app's footprint doesn't change. Compiled lists use 66 MB on disk, sources 4.7 MB |
| 2026-11-29 | Harness, real sites | Requests blocked | speedtest.net 89 → 26 requests; allrecipes.com 68 blocked; cnn.com 10 blocked | allrecipes still shows one ad via html-load.com ad recovery (needs scriptlets) |
| 2026-11-29 | Design note, phase 4 Spaces (not benchmarked) | Cost of Spaces | ~0 until used | One `TabStore` per Space a window has shown (a few hundred bytes). An isolated Space's data store is opened only when one of its tabs needs a web view. Tabs in hidden Spaces stay under the same app-wide tab sleep budget. Launch starts one async listing of data store ids (orphan cleanup), off the window's critical path. Re-run `Tools/bench` next session to confirm launch is unchanged. |
| 2026-11-29 | Design note, phase 5 extensions (not benchmarked) | Cost of extensions | ~0 with none installed | Launch reads `extensions.json` only if it exists (no file without extensions). The controller, bridge and toolbar views are created only when an extension is on. With extensions: one shared controller; each extension adds its background page (one web view; WebKit may share a process between extensions) plus its content scripts in each page. Tab events cost one snapshot diff per window per run-loop turn with changes (O(tabs), LCS only when the order changed). Update checks: one request at most once a day. Measure with Tools/bench and a few real extensions next session. |
| 2026-11-29 | Design note, phase 4 navigation (not benchmarked) | Cost of archive, split, Peek, overview, mini windows | ~0 until used | Auto-archive reuses tab sleep's loop (no new timer); `archive.json` loads only when something is archived or Archived Tabs opens. Split view adds one `TabSplit` per pair; the drop catcher view exists only during a tab drag. Peek and mini windows each make one web view while open and free it on close. Overview thumbnails (360 pt wide) exist only while it's open. One extra local event monitor (left mouse down, never consumes). Re-run `Tools/bench` to confirm launch is unchanged. |
| 2026-11-29 | Design note, phase 7 page tools (not benchmarked) | Cost of Reader, dark mode, translation, screenshots, sound | ~0 until used; small per-page checks | Nothing is created at launch except dark mode's user script, and only when dark mode is set to On or With my Mac (it's off by default; then Dark Reader's 362 KB engine is read from disk once and runs at the start of each main-frame page). After each finished page, with Reader on: one `isProbablyReaderable` call (4 KB script in its own content world); with Translate on: one text sample for NaturalLanguage plus a language-availability lookup. The translation model is made on the first such check. Sound: one KVO observer per live web view. The bundled JS adds ~456 KB to the app. Measure the per-page checks and re-run `Tools/bench` next session. |
| 2026-11-29 | Debug, `swift test` probes, fr.wikipedia.org/wiki/Trochilidae | On-device translation speed (fr → en) | first call 13–17 s (model load), then ~0.3 s per short text, 6 s per 20 pieces, 29 s per 100 | Same whether joined into one request or sent in parallel. Translating the whole page (7,463 pieces) up front would take ~30 min; with lazy translation the first text changes at ~7 s and the visible screen is done in ~60 s. |
| 2026-11-29 | Design note, phase 7 power tools (not benchmarked) | Cost of bangs, boosts, focus, web apps, notes, clipboard | ~0 until used | Launch: the boosts file is read only if it exists (then one small page script with every boost's CSS runs at document start on each main-frame page). Focus adds one nil check per main-frame navigation (a host lookup while a session blocks sites). Bangs: one dictionary-sized scan of ~80 triggers per keystroke, only when the text has a "!". Notes load when the panel first opens. Clipboard history (off by default): a 0.5 s timer only while it's on and Wisp is the active app, at most 50 items in memory. Web apps run in their own processes; the runner adds ~3.4 MB (Debug) to Wisp.app. Re-run `Tools/bench` to confirm launch is unchanged. |
| 2026-11-29 | Debug, phase 7 batch 4 | Launch-path additions | not measured | Reading `downloads.json` (at most 500 small records) and putting ~60 shortcuts on the menu bar. The Activity Monitor and assistant cost nothing until opened. Re-run `Tools/bench` next. |
| 2026-11-29 | Debug, one-off `swift test` probe (not kept) | Light sleep on one tab: WebContent memory | 3 processes, 340 MB → 2 processes, 153–163 MB (2 runs) | A real `TabWebController` in an off-screen window went through four heavy local pages, alternating two sites (127.0.0.1 and localhost; each page holds ~30 MB of JS objects and 20k DOM rows), then `dropCachedPages()`. Back still worked (it reloads). Ending WebKit's spare processes (`clearSpareProcesses`, memory pressure only) freed nothing here; it only matters after tabs close. Not yet checked inside Wisp. Other parts of "lighter tabs" (page checks on view, dark engine only when dark) not measured. |
| 2026-12-07 | `swift test` (debug) | Keyboard sound: key press → first sample out | 0 samples late + the output buffer (256 frames ≈ 5.8 ms asked) | `aKeyStartsOnTheNextAudioCycle`, offline render after an idle engine, every voice. Before: `NSSound.play()` per key, which sets up its own audio path (tens of ms, more after a quiet spell), and each sound was made on its first press. Not measured at the speakers. |

### 2026-12-07 — Link race against Search (Claude, Release, local server)
Method: a local server serves pages that click their own "Next page" link (in JavaScript) to the other host
(127.0.0.1 ↔ localhost, so each hop is cross-site with a page-process swap) and report Navigation Timing measured
from the click. Median of 25–30 hops; only hops where the page was visible count. 8 GB M-series Mac, macOS 27.2,
other apps running (load average 4–7), so expect ±3 ms between runs. Wisp: the user's profile (Shields on, Vimium and
a JSON formatter). Search: an empty test profile (no extensions). Times in ms from the click.

| Run | nav start | request | `<head>` | DOM ready | first paint | loaded |
|---|---|---|---|---|---|---|
| Wisp, before (old site hiding) | 22–24 | 30–31 | 41 | 66–68 | 75–77 | 80–82 |
| Wisp, site hiding by address | 20–24 | 24–29 | 38–42 | 48–54 | 57–64 | 64–73 |
| Wisp, same, extensions off (test build) | 22 | 26 | 33 | 43 | 53 | 61 |
| Search | 12–13 | 15–16 | 32–36 | 40–46 | 49–53 | 54–58 |
| Bare `WKWebView` app, Wisp's lists + extensions + settings copied | 10 | 14 | 24 | 37 | 45 | 51 |
| Bare `WKWebView` app, nothing added | 7–8 | 11 | 13–14 | 23 | 28 | 35–37 |

Main thread while idle with a song playing in the mini player (`sample`, 6 s): ~40% busy before (the aura's 24 fps
`TimelineView` re-laid out the whole window each tick). After the Core Animation change, the same views in a small
test window (`sample`, 5 s): main thread 0% busy and 0% CPU, against ~4% busy and 5% CPU for the old `TimelineView`
version in the same window (it's far more in Wisp, where each tick re-lays out the whole window). Not re-sampled
inside Wisp with a song playing.

### 2026-12-01 — Faster page loads and fewer awake tabs (Claude, probes; Tools/bench not re-run)
Standalone probes (Release `swiftc -O`, plain `WKWebView`s, local pages, 8 tabs each on alternating hosts so each
got its own WebContent process; summed `footprint` of the new processes; M-series Mac, macOS 27.2):
| Probe | Result | Notes |
|---|---|---|
| WebContent memory per tab, no user scripts vs 7 scripts in 7 content worlds | 11–12 MB vs 16.3–17.8 MB | 2 worlds in all frames (page + 4 iframes), 5 main-frame only |
| Same 7 scripts in 1 / 2 / 7 worlds | 14–15 / 15–16 / 16.5–18 MB | Each extra world ~0.4 MB; the first ~3 MB is mostly JS start-up a page with its own JS pays anyway. Merging rejected (DECISIONS). |
| First page load in a new web view, cold vs after `_warmInitialProcess` | 88–93 ms vs 106–113 ms (first run after a long idle: 414 ms) | No gain, rejected. |
| `_preconnectToServer:` from a web view that never loaded | connection seen by a TCP listener | Works without a page process. |
| `_setDNSPrefetchingEnabled:` | value stays off | Dead in this WebKit, not used. |

In the running app (2026-12-07, Debug build, local test server): hovering a sleeping tab opened a connection with
no request ahead of the click; a sleeping tab's snapshot on disk was 30 KB (1419×1034 JPEG) and was deleted on
waking. Load times not measured.

Expected effects, not yet measured in the running app:
- Return in the command bar skips DNS + TCP + TLS for history/bookmark pages and searches (typically 50–300 ms on
  real networks; 0 on the localhost bench).
- Awake background tabs at most 4 / 8 / 12 (was 6 / 12 / 24). At ~100–300 MB per real page process, that's roughly
  0.2–0.6 GB less on an 8 GB Mac with many tabs, 0.4–1.2 GB on 16 GB.
- Sleeping tabs: ~50–200 KB less of Wisp's own memory each (the snapshot moves to Caches). The 2026-11-29 bench had
  UI 77.1 MB with 49 tabs asleep, ~10 MB of it snapshots.

### 2026-12-15 — Mods store pictures (Claude, Debug build, off-screen window under a real app loop, % of one core)
| What's showing | CPU | Frames/s |
|---|---|---|
| Wisp's existing `WispSpinner`, for comparison | 8% | 30 |
| One picture moving (rain, fire, Spotify, page styles) | 6–10% | 30 |
| The heaviest pictures (keyboard 22%, filter 18%, VPN globe 16%) | 16–22% | 30 |
| Discover with the spotlight moving | 22% | 30 |
| A product page with its picture moving | 24% | 30 |
| Discover scrolled past the spotlight; any grid of still cards | 0–0.1% | 0 |

Only while the store is open. Not measured in Release. Measure animation under `NSApp.run()`: in a plain `swift test`
process any `TimelineView`, even the spinner, reads over 100%.

### 2026-11-30 — Places and tool discovery (Claude, not measured)
- With paper on (the default), the window draws a flat color instead of the behind-window glass, so the window
  server has one less blur to keep compositing. Paper patterns are one static `Canvas` pass, never animated.
- The Dev start page runs one history query (`recentHistory(limit: 400)`) when it appears or history changes, parsed
  in memory (O(entries)). The Study start page reads the decks file only when Quiz me is on and the file exists.
- The suggestion chip: one 1.5 s sleeping task per page moment (finished load), no timers, nothing while loading;
  first-use hints are computed once per new tab after 600 ms.
- Launch adds one settings write (`discovery.markLaunch`). Tab switch, page load unchanged. Not benchmarked.

### 2026-11-30 — Study tools (Claude, not measured)
- Nothing is made at launch. `StudyTools` (session, log, decks) is made the first time a study feature is used,
  or at launch only when a study session was running. The window's study state (`studyStorage`) is made on first use.
- While a study session runs: one sleeping task until the phase ends, plus the sidebar ring's 1 s `TimelineView`.
- The lecture panel polls the video's time every 500 ms, only while the panel is open.
- Lecture mode on: one small user script per page (`PlaybackSpeedMemory`, a few hundred bytes, three capturing
  listeners); off: nothing. Explain simply: a `willOpenMenu` override that only reads menu item identifiers.
- Hot paths unchanged (tab switch, launch, page load). Not benchmarked.

### 2026-11-29 — Everyday tools (Claude, not measured)
Hot-path changes, all by design and not yet benchmarked:
- Tab sleep's 60 s loop now also runs the memory budget pass. With the budget **off** (the default) it returns at
  once; with it on, it samples every process on the Mac once a minute off the main thread (the same work as one
  Activity Monitor refresh).
- Battery saver adds one IOKit power-source callback (pushed by macOS) and, on battery, a ~400-byte page script.
- Daily site limits add a 15 s timer only while a limit is set. Page watch adds one sleeping task while there are
  watches; each check is one hidden web view for up to ~40 s, then freed.
- Each navigation's focus check is still a single optional closure call when neither focus nor limits are on.
