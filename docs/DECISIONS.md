# Decision log

Newest first. Each entry: date, decision, why, alternatives rejected. Add a new entry instead of editing an old one.

## 2026-12-21 — Update and reopen tabs (Codex)

- The owner requested installation and relaunch from the stock Update button. This supersedes the manual GitHub install decision. Use an explicit click, no privileged helper, no changes to Gatekeeper or quarantine. Configured Sparkle distributions keep their own updater.
- Compare the GitHub asset size and SHA-256, require the running app’s designated requirement and Apple signing team, then check the bundle identity, tag and minimum OS. Stage on the installation volume and exchange bundles atomically. Keep the running app and its previous bundle until the new process confirms it received the session. Roll back on launch or handshake failure.
- Keep private tab URLs out of preferences, command arguments and recovery files. Transfer window and tab state over a one-time Unix socket. Verify the launched PID on the sending side and the parent signature and PID on the receiving side. Restore separate profiles and use WebKit interaction state where available. New private profiles do not retain login cookies. Block active downloads and prompt about possible edits.

## 2026-12-21 — GitHub update prompts (Codex)

- Builds without Sparkle read the public Aeris release list in a cookie-free ephemeral session. The list includes the preview channel. Compare numeric components, exclude drafts and incomplete Mac assets, and derive download addresses from strictly parsed tags and known Mac filenames. Display release text without active links or HTML. Opening the full GitHub release or downloading requires a click.
- Use a native sheet and the browser’s existing download handling. Keep signed automatic installation exclusive to configured Sparkle distributions. Disable the GitHub checker there to avoid two prompts. No new dependency, installer helper or privileged process.
- The owner requested a replacement of the existing Preview 4 archive and source. Retain the mod pins and single public root. Clients built before this change need one manual download. Later updates require increasing the release version.

## 2026-12-21 — Single public Aeris snapshot (Codex)

- At the owner’s request, replace the public branch history with a single root commit and point the existing Preview 4 tag at that snapshot. Keep the published ZIP and package bytes unchanged. Do not publish another build for this repository reset.
- Retire Previews 1–3 and their tags. This supersedes earlier instructions to keep those catalogs available. Older clients must upgrade to Preview 4 to fetch mods. Keep generated builds, private backups and signing material outside the source tree.

## 2026-12-21 — Soar wingbeat (Codex)

- The four flight feathers and leading edge use the approved Icon Composer curves. They rotate and flex around a common shoulder. The leading edge stays attached to the primary feather. A finite playhead lets the view rest without a repeating timer. Motion Off and macOS Reduce Motion both skip the movement.
- The lightweight app plays the wingbeat in the welcome header and new-tab wordmark. The full onboarding view plays it when the logo appears over the sky. Keep the original film optional and preserve the setup state on upgrade. The Dock and sidebar stay still.
- Publish Preview 4 with a separate release URL and the same signed package bytes as Preview 3. The visual changes do not require people to reinstall their tools.

## 2026-12-21 — Soar wing on Air blue (Codex)

- The owner chose Soar’s four white feathers and Air’s light blue gradient without clouds. This replaces the wind icon for the stock app and supersedes Lift and the monogram. Edit `App/Resources/AppIcon.icon` in Icon Composer. The sidebar, setup and Mods store reuse the app icon so their artwork stays in sync.
- Publish build 3 as a separate prerelease in the renamed Aeris repository. Earlier versions have signed catalogs that depend on their original downloads. Keep those assets available.

## 2026-12-21 — Lift, a symbol for moving air (Codex)

- The preferred direction is a single symbol for air and weightlessness. Replace the monogram concept with three tapered curves sharing an origin. Each is an editable SVG layer, so the system can light them individually.
- Use muted blue and peach in place of saturated jewel tones. Tinting uses separate brightness levels to preserve the edges. Keep the study outside the app until chosen.

## 2026-12-21 — Aeris monogram study (Codex)

- The requested design uses a single bold symbol. Draw the joined a and e as a single SVG path in Icon Composer. Separate appearance fills keep the glyph readable when macOS changes the background or tints the icon.
- Keep the study in `docs/design` for review. Shipping the new mark would need a separate decision about the installed app, online release and in-browser branding.

## 2026-12-21 — Temporary builds and one local release (Codex)

- Put DerivedData, SwiftPM scratch files, verification apps and unpacked test browsers in private temporary directories. Xcode registers even a build that has never run. Unregister the exact temporary path before removing it. Keep one ZIP per configuration and reuse the local mod folders and signature stamps. This trades incremental compilation speed for predictable disk use.
- Never sweep ignored files. The existing build folder includes original source, render inputs and a preferences backup. Run one-off experiments in temporary directories as well. Launching a development app now requires the installed browser to be closed because the two share a profile. The launcher no longer kills running browsers.
- Stage release deliverables through signing and verification. Replace the last local set only if its file list and digests still match. Unmanaged folders, changed files and links stop replacement. This avoids accumulating automatic backup folders while preserving manual changes. Published packages and tags stay separate.

## 2026-12-21 — Aeris Preview 2 (Codex)

- Distribute build 2 under `v0.1.0-preview.2` with `Aeris-macOS.zip` and matching packages. Keep the repository path and Preview 1 artifacts intact so old download links and package checks still work.
- Use the same development certificate as the published preview. Keep the prerelease designation and notarization warning until a Developer ID build is available. The installed app and public ZIP use the same universal build.

## 2026-12-21 — Rename the browser to Aeris (Codex)

- The owner chose Aeris. Use `Brand.name` in the interface and `PRODUCT_NAME` for the app, executable and macOS metadata. Keep the wind mark and Sage palette.
- Keep `com.wisp.browser`, `Application Support/Wisp`, `~/Applications/Wisp Apps`, Keychain services, preference keys and mod identifiers. Moving data or issuing a new bundle ID would split existing profiles. The Xcode project, scheme and Swift package names are internal.
- Preview 1 stays under its original name and URLs. New binaries require their own matching signed mod catalog and release assets. Do not overwrite Preview 1 or relax package checks.

## 2026-12-21 — Separate preview and production downloads (Codex)
- Publish the approved Apple Development build as a GitHub prerelease. State the Gatekeeper limitation on the download page. Reserve a different tag for Developer ID signing and notarization so an existing browser can still fetch its exact packages. Keep hardened runtime enabled. Strip local build paths before Xcode signs Release builds.

## 2026-12-21 — Ship a small browser and download individual tools (Codex)
- For the stock app, this supersedes the December 7 built-in mods, December 15 tool switches and December 19 packaged first-run film decisions. Settings alone cannot reclaim disk space. The welcome screen offers three independent downloads and works offline when skipped.
- Xcode builds the allowlisted StockWisp product from Packages. The nested WispKit developer package retains the earlier shell, tests and exporter. Splitting the dependency graphs keeps optional implementations out of the executable and avoids relying on linker stripping. See MODS.md for reduced tool coverage.
- Use release-specific HTTPS assets and seal the filenames, sizes and SHA-256 digests in the signed app. Avoid a mutable remote index that could authorize new native code. Only Debug accepts local feeds. Tools with native UI use a versioned C entry point, shipped separately and signed on the same team. No new runtime dependency.
- Installed means verified bytes on disk. Pause changes settings. Uninstall removes the file and any Shields rules while preserving user work. Loaded Swift images can remain in memory until quit because unloading registered Swift metadata is unsafe. Recommend locally using installed tags, without collecting page or browsing data.
- Keep the optional Sparkle feed separate from the mod feed. Notarize native libraries alongside the browser and DMG for distribution. Ad-hoc hardened hosts cannot load ad-hoc native mods on the test Mac. Use a matching signing identity for local development. Before distribution, display the public team identity locally and require explicit selection when multiple teams are available. Leave password entry to Apple’s notarytool.

## 2026-12-20 — External links during startup (Codex)
- Only a link activation from a visible, foreground main frame may request another app. Restores, hidden previews and redirects cannot grant permission. A startup timer would miss delayed page scripts. A WebKit link activation alone may be synthetic, so ask in Wisp and recheck the page and window before opening.
- Reject Safari schemes and resolved Safari handlers, including Technology Preview. Send approved links to the specific app the user saw in the dialog. Leave the macOS default browser, existing Safari processes and system login items untouched.

## 2026-12-20 — Release checks and data loss prevention (Codex)
- A Rewind preflight differs from tab sleep. Check only displaced tabs, including closed windows and sleeping tabs. Keep the existing page when its tab, URL and Space match. An edited field or unreadable frame offers Open beside or Cancel. Saving raw form data in the Rewind database would violate its retention rules. Invalidate pending checks on new input and recheck after the busy warning. Duplicate cleanup shares the same conservative probe.
- Opening browser chrome invalidates pending autofill work. Check the key window and focused web view before showing suggestions or acting on a choice. Focus notifications alone missed pages that requested focus during a vault read.
- Use the approved Sparkle 2 dependency in configured distribution builds only. Pin the official archive checksum, sign helpers inside out, require a signed feed and archive, and update from the stapled movie-free application. Exclude the disposable first-run bundle to avoid racing the offline replacement. An ad-hoc app with embedded Sparkle passed static verification but failed library validation on this Mac. Require matching signing identities for local checks too. Keep Apple capability grants, signing keys and distribution URLs out of the source tree.
- Each sheet disables and hides the content directly below it from accessibility. A weak marker in the presenting window routes Escape to that sheet without changing shortcut handling in another window. Space drops carry an own-process identifier and resolve indices at drop time so a reorder preserves login stores, locks, proxies and budgets.

## 2026-12-20 — Everyday browser commands (Codex)
- Section 7 explicitly asks for configurable browser actions. This revises the earlier fixed numeric navigation scheme. Keep the usual numbered tab, Space and Settings defaults but register them as ordinary ShortcutActions with conflict handling. Native macOS editing, application and window management keys remain reserved.
- Sorting is an explicit command. Preserve pins and folder membership. Domain sort uses the display host, age uses creation time, and memory uses a one-time sample with shared PIDs apportioned across this window. Unknown page measurements sort last. Duplicates require identical URLs, including query and fragment. Skip visible, pinned, split, loading, playing or edited pages.
- Search actual rendered text in the overview after a 220 ms pause, returning only a match flag. Skip protected pages. Sleeping pages can match the existing opt-in text index. This avoids a permanent second index and waking tabs just to search. Reader estimates use the existing eligibility probe.
- Keep fifty accepted calculations and five regular window layouts in memory. Filter WebKit state with Rewind’s form scrubber and cap back-list inputs at 8 MiB per layout. History clear and site forgetting drop the window stack. Private, locked and covered windows do not enter it.
- Use a single saved queue for direct web downloads, plus one alarm. Resume overdue plans on launch. Require the same Space, same isolation mode and an unlocked profile. Remove a plan before dispatch to avoid duplicate downloads on restart. An interrupted dispatch may require rescheduling.
- Space transfer is a user-selected, unencrypted JSON file up to 100 MiB. Merge tabs from regular windows into one fresh Space, remap tab identities and pause imported Live Tabs. Validate addresses and identifiers. Do not copy device authentication, proxy configuration, cookies, arbitrary files or opaque WebKit state. Local pages and video links become placeholders.

## 2026-12-20 — Privacy Center (Codex)
- Keep at most 200 events per window in memory. Clipboard notices observe standard page-world read and write methods. Forward only an operation name, use WebKit’s frame origin for attribution and leave the site’s return value alone. Sites can spoof or bypass notices, so these events never authorize access. Extension activity is opt-in and describes observed requests and decisions. Enumerating extension permissions would overstate actual activity.
- Bind timed grants to one exact trusted origin, tab and window. Recheck remembered blocks and challenge private or third-party requests each time. End capture directly for camera and microphone. WebKit offers no equivalent location stop, so disclose a reload before timed location access and on the early-end button. Location prompts require the macOS 27 delegate.
- Temporary windows reuse private-window isolation with a separate nonpersistent store and no extension controller or extension window adapter. This avoids a durable profile directory. Strict keeps a saved Everyday configuration so switching back restores custom choices.
- Sensitive domains match at host boundaries. Filter the snapshot handed to Rewind separately from session restore. With any protected host, omit all opaque back and forward states from new Rewind moments because they can reference previously visited sites. Existing history and previously captured data are left intact. macOS screen capture and independently installed software are outside this setting.

## 2026-12-20 — Performance and battery (Codex)
- The pointer can stage one sleeping tab’s JPEG locally without loading its site. Keyboard switches stage the image asynchronously on cache miss. This avoids waiting on a disk queue during view creation and retaining images for every sleeping tab. Private windows keep their images in memory.
- Predictive waking loads a real page, so it requires a separate opt-in and prefetch enabled. Wait 650 ms in the key window. Require an eligible HTTPS page, normal memory pressure, unmetered network and AC. Exclude private, locked, panic and forget-on-close contexts. After 15 seconds try to sleep an unused prediction through the usual busy-page guard.
- Reuse the existing once-a-minute budget check. Attribute each known page footprint across all tabs reporting that PID. A web view identifies its own page directly even if the responsible process is a launcher. Still require responsibility for extra helpers. No new private API. A Space cap applies only to measurable page usage. Charge app and common overhead to the global budget and favor inactive Spaces for eviction. Do not infer unknown per-Space costs from the app total.
- Use macOS power callbacks for temporary lightweight rendering, reduced motion, autoplay hold, less prefetch and earlier sleep. The trigger is Low Power Mode or 20% or less on the internal battery while unplugged. Leave manual appearance settings untouched.
- Activity Monitor estimates energy pressure from three CPU readings per page process. Below 5% of one core is low, 5% to under 20% is medium and 20% or more is high. Shared tabs show the same rating. Report measured net memory change after a manual sleep request separately from the existing battery estimate. Keep at most 120 aggregate samples per series. Clear live history on close and optional session history when turned off or on exit.
- Retain the offline introduction, audio and existing drag-and-drop packaging. A trial encode at the original download target reduced image fidelity. No release asset or signing changes.

## 2026-12-20 — Student Desk (Codex)
- Store explicit assignment snapshots in each Space’s existing Boards directory as `student.json`. Reuse the Canvas access rules and file invalidation. Keeping a copy of quotes, notes and citations lets a user close the original tabs or remove a highlight without changing a submitted bibliography. Never wake tabs to read metadata.
- Connect existing ideas by shared sources so each connection can be checked on a real page. Keep the existing cross-Space idea library and grade only due cards from the current Space. Practice uses the existing on-device quiz model and tracks the source per question.
- Use system PDFKit and Vision on demand. Keep the search index in memory and export a separate PDF. PDFKit dropped new outlines in a file-backed incremental write on the test Mac. Inserting and immediately removing a blank page forces the full writer to include bookmarks. Only offer this on documents that allow changes and assembly.
- Parse a bounded math grammar in BrowserCore. Local arithmetic, equation steps and plots share one expression tree. This avoids evaluating selected text as code or relying on generated answers. Solve linear and quadratic equations algebraically and show numerical substitutions for other expressions.

## 2026-12-20 — Research and contextual questions (Codex)
- Keep Compare Tabs’ existing four-column layout. Ask across tabs supports six pages using separate bounded excerpts in one on-device session. Include the opening and passages matching the question. The user checks the sources before reading. No new fetching or waking sleeping tabs. Canvas uses weak references to the actual preview views, Live Tabs use the readings already on file.
- Research emits statements and source numbers. Reject invalid numbers and construct links from the chosen addresses, stripping credentials and fragments but retaining query strings for distinct articles. Escape Markdown metacharacters. Number validation cannot guarantee a claim is true. Show the excerpt behind each citation. Page differences use ordered text changes so the model cannot invent a revision.
- A page never chooses a browser action. Offer Show tab and Pin or Unpin on the original, still-current source, even in automatic mode. Ignore closed or navigated tabs. Tidy Tabs supplements local folder suggestions with link and title overlap checks. Archive requires user selection.
- The local history model receives search terms alone. Calendar dates and database matching use the existing last-visit records and the optional page-text index. A second embedding database would duplicate browsing data and require its own removal path.
- Save named prompts per Space in workflows.json. The `?/` prefix bypasses ordinary search completions. Running a workflow reopens the source picker. Private windows cannot use saved prompts. Selection chat separately previews exactly the text to be sent and names the provider. Pass no source URL, page body or image. Figure text comes from accessible labels, captions, math annotations and optionally on-device OCR. Private chat retains its local-only rule.

## 2026-12-20 — Start page icon quality (Codex)
- A first successful download can be just 16 px. Rank page-declared artwork, decode the best representation inside each ICO and compare actual pixel sizes against the latest memory or disk copy after each await. Keep the larger image when downloads race. Redraw visible tiles and refresh their tint on improvement.
- Render SVGs at 256 px and cap new rasters at that size without enlarging smaller sources. This gives the 26 pt shortcut room for hover scaling on Retina displays. Keep one shared cache with a 12 MiB memory cost limit.
- Use only icon files and declarations from sites the user opens. No hidden page loads or external icon lookup service receiving the user's shortcuts. A non-private start page can check the site's standard icon paths via its Space session. For Google Search only, try the same-origin product mark because its standard favicon fell short of 2× resolution. In private windows the shortcut list only reads existing cached images.

## 2026-12-20 — A quieter start page (Codex)
- Revises the 19 December Sage start page after the request for a cleaner front page and a new wallpaper. Give shortcuts the first row under search. Replace the two large statistics panels with a single status line and put sleeping tabs and sampled memory in its help text. Keep the greeting, time and Space accent.
- Draw the default lake in one static SwiftUI Canvas. Light and dark follow the window. A video would require continuous playback and photographic variants would need additional bundled images. Keep custom wallpaper ahead of the built-in scene, preserve Study and Dev desks, and keep personal wallpaper and widgets out of private windows.
- Clean transient counts and loading labels only on history-derived shortcuts. Keep original URLs, stored page titles and named favorites unchanged.

## 2026-12-20 — Window, tabs and start page (Codex)
- Use a small snapshot of the existing web view for hover previews. Scroll and playback act on that same page. Duplicating the page would create a second session and repeat its network traffic. Sleeping tabs keep their saved snapshot.
- Group consecutive tabs by site for display only. Reordering them or creating folders would change the user's tab order. Keep the new page slide off during split view, Lightweight Mode and reduced motion. Zen Mode is temporary per window so leaving restores the previous controls.
- Keep the command bar as the default for ⌘T. The start page, widgets, custom wallpaper, hover widening and site tint are opt-in. Save the checklist with the Space, reset checks by local calendar day, and keep widgets out of private windows. The calendar is a month picker and needs no account access.
- Weather uses Open-Meteo geocoding and current conditions through the Space's configured session. Send a city only after the user enables Weather and applies a city. This avoids device location access and additional SDKs. See [geocoding](https://open-meteo.com/en/docs/geocoding-api) and [forecast](https://open-meteo.com/en/docs).

## 2026-12-20 — Independent Canvas websites (Codex)
- Supersedes the single active preview in the Canvas entry below. The user wants to interact with several websites together. Keep a set of running website card IDs per open board. Two cards for the same URL can navigate independently, sharing the Space's normal cookies. Keep the current local movie separate so starting a website never interrupts it.
- Keep running cards mounted during pans to preserve their state. Loading all saved cards automatically would incur network and memory costs on every open. Use explicit starts, individual stops and a stop-all button when multiple previews run. No active IDs are saved.

## 2026-12-20 — Live Tabs and Canvas (Codex)
- Live Tabs reuse Page Watch's isolated picker and text normalization, with their own per-Space data and no notifications. Sample an open source every five seconds. When asleep or closed, check in one temporary view using the current profile about every five minutes while displayed. Back off to 30 minutes after three failures. Reject readings at another address. Keeping every pin open would tie memory to the number of pins.
- Store explicit pins and canvas cards locally in separate JSON files in Boards/<Space UUID>. Images are separate JPEGs. Videos reference the original file to avoid duplicating large movies. Private windows and locked Spaces have no access. Deleting the Space deletes both files and images. Skip pages set to forget on close.
- Draw a viewport over world coordinates. Instantiate a normal tab controller or local movie player for a single activated preview. This avoids background loads for every card when reopening a canvas. Closing the board releases playback. No new package dependencies.

## 2026-12-20 — Flying a shorter route (Codex)
- Supersedes the double-speed approach below. The compressed turns were disorienting. Start by the
  last grassy ridge, extend the meadow to the lip of the valley, build speed in a single descent
  and carry more height through the first bend. Bank into the last bend, then ease into the climb.
- Render the first eight seconds at 48 fps in the existing 3D world. The camera spline matches the
  position, orientation and velocities at the original start of the climb. Vegetation, wind and river
  motion use real elapsed time. The shutter follows projected motion and returns to the original
  exposure by the join. Keep the previous cut's last seven seconds and stereo audio intact.
- Ship the finished HEVC asset. No app-side camera simulation, playback-rate changes or new runtime
  dependencies. Only the film size and checksum change in the app.

## 2026-12-20 — Timing the valley flight (Codex)
- The 15 seconds include the slow sky pan. Start 5.5 seconds into the original meadow path and
  travel at twice the original speed for seven seconds. Render one second of deceleration in the
  original 3D scene, reaching the old 21-second pose at eight seconds. Keep the last seven seconds
  at their original speed, copying the encoded frames from the old 22-second keyframe onward.
- Bake the timing into the movie to keep playback at 48 fps and avoid a runtime rate change. Retain
  the opening haze and use the last 15 seconds of wind with its original pitch and a new fade-in.
  The last frame still matches the live camera. Keep the sky, cloud and browser timing unchanged.
- Verify the packaged duration in the offline probe and compare the film to the player's endpoint
  in FirstRunFilmTests. Update the size and digest together when changing the source.

## 2026-12-20 — Opening Wisp under the cloud (Codex)
- The desktop stays visible around the flight. Showing a full-opacity window there made the frame and
  shadow pop into view before the old uniform fade. Pass a CloudReveal only to windows created from
  this setup completion. Set opacity to zero and suppress the native opening animation before showWindow.
  Preserve normal launch, Settings reruns, private windows, pre-existing windows and saved frames.
- After the initial layout, drive window opacity and Metal from one elapsed-time clock. The shader samples
  the existing 3D noise field to vary when each part of the cloud clears. Premultiplied alpha reveals the
  live window underneath. A short final taper on the overlay also handles stalled drawables.
- Restore opacity and native window behavior even on cancellation. Let clicks through when the browser
  reaches full opacity. Skipping the flight, motion off, Reduce Motion or unavailable Metal avoid staging.
  The larger window, desktop fade, flight camera and welcome screen stay unchanged.

## 2026-12-20 — A smooth fade around the larger flight (Codex)
- After watching the floating intro, the user wanted a bigger image and a smoother edge. Supersede
  the 86% × 87% bounds and 1,560 pt cap below. Fit the window to 97% of the visible desktop with
  the same aspect limits so it still leaves room for the desktop, menu bar and Dock.
- Remove the sinusoidal ripples. Use distance from a rounded perimeter, in units of window height,
  for a consistent fade on all four sides. Two masked Gaussian blurs soften fine detail first, then blend
  the colors. A shared opacity mask makes the outer pixels fully transparent. Desktop content shows
  through the window directly. The app never has to capture the desktop.
- Keep all three masks below the controls and reuse them for the film, Metal sky and cloud transition.
  Keep the flight timing, audio, skip behavior and browser handoff unchanged.

## 2026-12-20 — The first flight leaves the desktop visible (Codex)
- At the user's request, replace the display-sized overlay with a centered borderless window inside
  the selected screen's visible frame. Allow up to 86% of the width, 87% of the height and 1,560 pt
  across. Limit the aspect ratio so the scene stays legible on wide and portrait displays.
- The previous film-only mask grew beyond the window and vanished after the opening fade. Put the
  player, Metal sky and tint under one permanent, irregular alpha mask. A second mask confines the
  Gaussian blur to the perimeter. The center stays sharp, and there's no hard edge at the handoff.
- Keep controls in a separate hosting view in the same window. This preserves the native input path
  and protects controls from the edge effect even on small screens. Keep the existing motion settings,
  skip behavior, audio and cloud timing. Setup reopened in Settings keeps its usual window.

## 2026-12-19 — Offline first launch from a copied app (Codex)
- Supersedes the mounted-DMG requirement below. The user wants to eject immediately after copying Wisp
  and still keep the full 4K intro. Play the verified recording in place, with no download or installer.
- Sign the browser once without the movie. Archive that exact app in `AfterSetup.zip` next to the film
  in a second signed copy. For distribution, notarize and staple both forms and the DMG. This costs an
  extra compressed copy during installation but avoids modifying sealed resources or signing on the Mac.
- On first-run completion, use the existing film actor to clear any legacy cache and replace the running
  bundle with its movie-free counterpart. Verify both signatures, match the running copy, its designated
  requirement for certificate builds and the complete Info.plist. Recheck the directory identity before
  replacement. Use a same-volume replacement directory. Never elevate or touch the original disk image.
- Leave read-only copies intact and retry on normal launches. Interrupted setup keeps its film. Once a
  shared copy has been cleaned up, other accounts using that copy start on the animated sky. Separate
  copies each have their own flight. The extra package is no longer needed for drag-and-drop.

## 2026-12-19 — Disposable first-run recording (Codex)
- Keep the full 4K approach outside Wisp.app. Deleting a resource inside a signed app would invalidate its
  seal. The only playback copy Wisp owns is `~/Library/Caches/com.wisp.browser.FirstRun/Meadow.mp4`.
- For drag-and-drop, put `App/FirstRun/Meadow.mp4` at `.background/Wisp-Meadow.mp4` on the Wisp DMG.
  On first launch, look on mounted local read-only Wisp volumes. Debug builds also read the checkout.
  `scripts/make-first-run-pkg.sh` builds a separate offline installer that stages the movie in the current
  user's cache alongside an installation in ~/Applications. No download or search through user files.
- Check the expected size and SHA-256 before playback. Update both in `FirstRunFilm.swift` when replacing
  the source. The live sky is independent, so unavailable media goes straight to the logo and walkthrough.
- One actor serializes staging and removal. Finish first run to unlink the recording, including when the
  user bypasses the tour. On a subsequent normal launch retry cleanup in case the app quit mid-handoff
  or a package upgrade reinstalled the film. Leave installer files, development masters and other cache
  entries alone. Only remove the cache directory if empty.

## 2026-12-19 — Continue the flight during setup (Codex)
- The user wanted sharper detail and continuous flight with sound. This supersedes the frozen sky and
  pre-rendered exit below. Render the existing 3D valley at 3840 × 2160 and keep 48 fps. The larger
  HEVC file exceeds the distribution budget. A 900p encode lost grass and branch detail at Retina sizes.
- The duration of setup is unknown. A looping film would need to reset to a fixed pose when the user
  finishes. Instead the camera starts at the recorded pose, drifts and banks with the wingbeats and
  accelerates directly into a volume of vapor. Keep the native controls steady for reading and clicking.
- The Shell package copies the shader, weather and skyline textures, and two stereo tracks together.
  System MetalKit compiles the local shader at first run. No extra SDK component or third-party runtime
  is needed. Prewarm the renderer and overlap the wind with the approach. Release the decoder when
  the sky draws. Without Metal, keep the last movie frame and let the browser open immediately.
  Pause the hover on deactivation or motion off. Tear down both audio players and the surface at dismissal.

## 2026-12-19 — The sky stays behind setup (Codex)
- This replaces the 20-second meadow cut. The user chose the Cirrus flight, a logo reveal, sky behind the
  walkthrough and a flight into a cloud on completion. The local 48 fps HEVC file has a quiet wind track
  that fades before setup. Keep the approach and cloud continuation in the same asset and decoder to avoid
  a second load, crop mismatch or black frame. The playback boundary at 28 s holds the exact sky frame.
- The source of the soft edge is a feathered layer mask and defocus baked into the opening. Drive the native
  layer fade from elapsed time under the motion setting. Relying on SwiftUI alone skipped intermediate opacity
  values in the player test. Only the short fades need updates. Setup holds the sky without a running movie.
- Keep native, interactive controls over the sky. On completion, remove them before resuming playback and
  open the actual window under the cloud, avoiding a simulated browser screenshot. Click or key skips either
  shot. Media failure and playback stalls fall back to usable setup or the browser. Motion Off, Reduce Motion,
  setup reopened from Settings and ordinary launches bypass the movie. No new runtime dependency.

## 2026-12-19 — One edge peek for the sidebar and the tab bar (Claude)
- **Asked:** the hover that brings back a hidden sidebar, for tabs on top and at the bottom too.
- **What:** `SidebarPeek`'s state machine (build off-screen, slide, park at zero opacity, let go after 30 s; hover
  strip in the window's margin; `PointerPresence`; stay out while a menu, pop-up, drag or child window is open) moved
  into a generic `EdgePeek` that slides from any `Edge`. `SidebarPeek` and the new `CompactBarPeek` are thin cards on
  it. The top strip skips the 84 pt window-buttons corner, which keeps its own hover.
- **Rejected:** a second copy of the peek for the tab bar: the sidebar's version holds several hard-won fixes (stuck-open
  hover, full screen's title-bar window, Liquid Glass flashing on fade) that would have to be kept in step twice.
- **Menu bar:** a window whose top is at the screen's top gets macOS's menu bar dropped over it when the pointer
  reaches the top (full screen, or "Automatically hide the menu bar"). The top bar rests below it instead of half under
  it, measured each time it comes in, and doesn't leave room for the window buttons there.

## 2026-12-19 — Restore the previous meadow flight (Codex)
- The user preferred the earlier approach. Restored the exact 20-second, 30 fps movie from `d124ebd`,
  including the six-second sky tilt. This supersedes the stabilized version below. Playback code is unchanged.

## 2026-12-19 — Stabilized meadow approach (Codex)
- The original opening flew low and fast over individual plants. To keep the meadow readable from the first frame,
  the render now includes continuous terrain under the grass. The camera starts higher, accelerates from 1.4 to
  4.47 m/s over 5.5 seconds and follows a smooth altitude curve independent of the small hills.
- Render at 60 fps with a short exposure based on scene depth. Blending whole frames left trails on the flowers.
  The complete 20-second flight, including the final sky tilt, uses one camera path. No extra app animation or timer.

## 2026-12-19 — End the meadow flight in open sky (Codex)
- Keep the full 14-second valley approach. Continue the same camera path for six seconds, easing the
  bank to level and tilting up past the peaks into a matching upper sky. This leaves the welcome dissolve
  over light clouds without speeding up the flight or adding another transition in the app.

## 2026-12-19 — Longer flight through the trees (Codex)
- The first cut lost depth when the camera cleared the meadow. The 14-second shot follows a longer route
  through groups of evergreens, banking as the foreground drops away. Near branches keep crossing the frame
  through the dissolve. Slowing the original sequence would have prolonged its nearly still ending.
- Keep the same file name and player. Playback time and the decoded duration already drive the handoff.

## 2026-12-19 — Meadow flight on first launch (Codex)
- The requested drone-style film supersedes the see-through desktop wind intro. The wind mask now lives with
  Focus time limits, which still use it. The welcome screen supplies the branding as the film dissolves.
- A silent, local HEVC clip keeps first launch offline and avoids running a 3D scene in the browser. The shot
  combines a generated mountain backdrop with rendered rolling terrain, moving grass and flowers. A native
  AVPlayerLayer fills the display and crops around the center. No new package or network request.
- Keep the existing motion and first-run gates. Input skips immediately. Missing media, decoding failure or
  two seconds without playback progress release the overlay so setup stays reachable.

## 2026-12-19 — Settings' explanations behind an ⓘ (Claude)
- **Asked:** make the Settings menu simpler; extra info can be an "i" with a hover.
- **What:** `DesignSystem/InfoButton.swift`: `WispInfoButton` (an ⓘ that opens a `wispPopover` card after 150 ms of
  hover, or on click, where it stays until a click outside or Escape) and `WispInfoLabel` (a name plus ⓘ). A new
  environment value, `wispFormFooters`, makes `.formStyle(.wisp)` draw a section's footer as an ⓘ beside its header
  instead of a paragraph; `SettingsPaneView` sets it to `.info`, so every Settings section changes at once while
  sheets and setup keep their text. Sections that had a footer but no header got a short header or moved the text to
  an ⓘ after the setting's name (Handoff, Set up again); the Shortcuts page's empty footer-only section joined the
  first one. Tool rows and `FeatureToggle` (in Settings only) put their summary behind an ⓘ.
- **Kept visible:** statuses aren't explanations, so they stay: the passwords' leaked/weak/reused warning moved from
  the footer into the card, "Needs the Assistant" stays under a tool's name, and site permissions' Forget All moved
  from the footer into the card as a row. Secondary lines in rows that show data (site limits used, web app hosts,
  bang addresses) are unchanged.
- **Why a click too:** hover alone can't be reached from the keyboard or VoiceOver, and a click is what people try
  on an ⓘ. `.wispHelp` tooltips were rejected: they wait 700 ms and cut text at three lines.

## 2026-12-19 — Sage's type and shapes in every Space (Claude)
- **Asked:** some places still had the old fonts and style. The user cares about the fonts and shapes, not about every
  Space turning sage.
- **What:** `Font.wispDisplay`, `wispTitle` and `wispTagline` are now Sage's plain SF Pro (regular, medium for small
  titles; no Expanded, no Rounded), so every screen and separate window (setup, mini window, video note) changes at
  once. `.wispTitleFont` and the new `.wispDisplayFont` add the tight tracking a `Font` can't hold; plain call sites
  moved to them. The Noteworthy hand font is gone (the Study place now uses the same type), and the leftover rounded
  and expanded fonts in the Tools menu, tour and private start page went plain.
- **Shapes everywhere:** pill buttons, the segmented picker's pill choice and rounded track, Settings' 9 pt rows and
  20 pt pane headings, and the 10 pt address field are the same in every Space. Only colors follow the Space:
  `WispSage.pill(_:sage:)` is pale sage in a dark Sage window and plain ink or white elsewhere; cards, page and tint
  stay per Space ("Sage everywhere in a Sage window").
- **Supersedes:** the expanded SF Pro of "Brand" for headings.
- **Left alone:** illustrations in the Mods scenes and the Vinyl player's record label, which draw their own type.

## 2026-12-19 — Sage everywhere in a Sage window (Claude)
- **Asked:** Sage on the sidebar, Settings and everything else in Wisp, not only the start page.
- **How:** one environment flag, `wispSage` (set on the window's root from `BrowserWindowModel.isSage`: a Sage Space, not
  private), read by the shared pieces, so every screen built from them follows without its own code: Wisp buttons become
  pills (primary black in light mode, pale sage in dark mode), `WispCard` sections white or lifted near-black, the segmented
  picker's choice a pill, page and screen titles Sage's plain tight type (`.wispTitleFont`, `WispPageTitle`), Wisp's pages on
  a sage-tinted sheet, Settings' selected section and the command bar's lit row a sage band, the sidebar's address field white,
  its Space dot a pill, the memory gauge sage, and the Simple mini player on a Sage panel.
- **Tint:** a Sage window's tint is Sage's accent (switches, check boxes, menu highlights, focus rings, links' loading line).
  This is an exception to "one ink accent for every Space"; other Spaces keep the ink tint.
- **Left alone:** the Vinyl and Aura mini players (their colors come from the cover), private windows (always their own dark
  look), web pages, and windows outside the browser window (onboarding, web apps, the mini window), which don't have the flag.
- **Rejected:** a sweep through every screen's own colors (hundreds of call sites, and new screens would miss it), and
  making `Font.wispTitle` itself switch (a static font can't see the window).

## 2026-12-19 — Sage, Wisp's new look (Claude)
- **Asked:** a new design language: cleaner type, a core color with white and black, hazy and modern. Explored on a design
  canvas (copies in `docs/design/`): 24 core colors, a cobalt dashboard look from a reference, then 12 elegant colors in white
  and black. The user picked **Sage** (a muted grey-green) and asked for it in the real app.
- **What it is:** `DesignSystem/Brand/WispSage.swift`: six colors, an adaptive accent, the window theme, the gradient panel
  (`.wispSagePanel()`: pale into sage in light mode, near-black into deep sage in dark mode, 12 pt corners), big figures with
  sage decimals (`WispFigure`), and black / pale-sage pills.
- **A Space color, and the default:** `SpaceColor.sage`, used by new Spaces and the Home Space of new installs. Saved Spaces keep
  their colors, and a Space saved without one still decodes as Black & white, so nobody's look changes on update; picking
  Black & white goes back. This supersedes "Breeze is the default for new Spaces" in "Brand"; Breeze stays as a color.
- **Paper too:** Everyday paper in a Sage Space takes a sage tint (desk, sheet and wind lines), because with place looks on
  (the default) paper hides the Space color and Sage would never show. Study and Dev paper keep their own look.
- **Start page:** in Sage Spaces (glass or Everyday paper), the greeting is the heading (44 pt, regular, tight tracking) with
  the date and time above it, the shortcut sits on a black pill, and two Sage panels show what Shields blocked in this window
  and how many of its tabs are awake (plus memory when the budget samples it). Real numbers only, read from tabs already in
  memory, so they cost nothing to keep.
- **Type:** the canvas used Inter Display. The app uses the system font (SF Pro) at regular weight with tight tracking, which
  looks almost the same and adds nothing to the download. Rejected: bundling Inter (a dependency and download for a small
  difference).
- **Rejected:** a separate "Wisp look" setting next to Space colors (two places that pick color), changing every saved Space to
  Sage on update (overrides people's choices), Sage as the app tint (the "one ink accent" decision stands: black buttons are
  part of the design anyway), and the chart of blocked trackers by day from the design (Wisp keeps no history of them;
  inventing one for a chart isn't worth the storage).

## 2026-12-17 — Security per site (Claude)
- **Asked:** the last privacy idea, "WebKit's hardened mode per site". Three levels: Standard; Hardened
  (`WKWebpagePreferences.securityRestrictionMode = .maximizeCompatibility`, public API in macOS 26.4: no JIT, more memory
  tagging, a process of its own, pages keep working); Lockdown (`isLockdownModeEnabled`, public since macOS 13: Apple's
  Lockdown Mode for that site only). A level for every site plus sites set otherwise, so both "harden my bank" and "harden
  everything except this game" work.
- **Per navigation:** WebKit takes it per main-frame load and gives frames and popups the same, so it's set in
  `decidePolicyFor` each time and a change reaches open tabs on their next load (the panel reloads the tab).
- **Never loosens:** Standard leaves WebKit's defaults rather than setting Lockdown off, so a Mac in Lockdown Mode stays locked
  down; the UI says so. Before macOS 26.4 Hardened isn't offered; a stored Hardened there falls back to Lockdown (stricter, not
  weaker).
- **Cost:** nothing at Standard. Hardened and Lockdown pages run in separate web processes, so a mix costs one more process.
- **Nested pop-ups:** the panel's level picker is a `WispMenuPicker` inside the Shields `wispPopover`. The window's host draws
  pop-ups from a preference read with `overlayPreferenceValue`, and preferences from inside that overlay never reach it, so a
  pop-up inside a pop-up silently didn't open. Each card now reads its own content's pop-ups and draws them in window
  coordinates, ignoring clicks on them so the outer card stays. Rejected: a segmented control in the panel only (would leave
  the camera/microphone pickers broken), and a shared per-window pop-up stack (more machinery for one level of nesting).
- **Rejected:** a Shields-wide "strict" switch (all or nothing breaks too much), guessing which sites to harden (no good
  signal), private `_` preferences for JIT (public API covers it).

## 2026-12-17 — A proxy per Space (Claude)
- **Asked:** the next privacy idea (seventh on the list). The user chose the scope: Spaces with their own cookies each get a
  proxy, and one more covers every Space that shares cookies plus private windows. Rejected: letting an existing Space switch to
  its own cookies later (it would be signed out of every site), and proxies only for own-cookie Spaces (shared ones left out).
- **Why per data store:** WebKit's only proxy API is `WKWebsiteDataStore.proxyConfigurations` (macOS 14+, Network's
  `ProxyConfiguration`), set for a whole store. Spaces that share cookies share `WKWebsiteDataStore.default()`, so they can't
  differ. `BrowserSettings.proxy(for:)` says which applies.
- **Kinds:** SOCKS5, HTTP and HTTPS (HTTP CONNECT with TLS to the proxy), plus a Tor Browser shortcut (SOCKS5 127.0.0.1:9150,
  only while Tor Browser is open). The editor says plainly that Tor through Wisp hides where you are, not who you are, since
  Wisp doesn't look like Tor Browser to sites.
- **No leaks:** failover is off, so a proxy that's down means no page rather than a quiet direct load. Names are left to the proxy
  (SOCKS5 requests by name; a WebKit test with a `.test` name that can't resolve proves it). `localhost` stays direct. Wisp's own
  fetches for a Space (site icons, search suggestions, Copy Image) go through the profile's `proxiedSession`. Changing a proxy
  takes effect at once: a test with keep-alive tunnels shows the old proxy gets nothing more. App-wide requests that aren't for a
  Space (filter list updates, page watch, the leak check, currency rates, extension updates) still go direct.
- **Passwords:** in the Keychain (service "Wisp Proxy", one item per proxy id), never in settings. Each save makes a new id, so
  WebKit and the Keychain both see a change even if only the password did. Read off the main thread at launch; until it arrives
  the proxy is set without it, so pages wait at the proxy instead of going around it.
- **Test button:** loads Apple's tiny "Success" page (the one macOS uses to see if it's online) through exactly the configuration
  pages use, and words the result (`ProxyCheck`), including Network's POSIX EAUTH for a refused SOCKS5 sign-in. Only on a click.
- **Error wording:** through a proxy, WebKit reports a proxy that's off as "Could not connect to the server" (-1004) and a site
  the proxy couldn't reach as "bad URL" (-1000). Error pages in a proxied Space say "Couldn't connect to your proxy." and "Your
  proxy couldn't reach this site." instead, plus which proxy it is.
- **Where:** `BrowserCore/Proxy/` (`ProxyServer`, parsing pasted `socks5://user:pass@host:port`, `ProxyCheck`), `WebEngine/
  WebProfile+Proxy.swift` (WebEngine now imports Network), `Shell/Proxy/` (Keychain, Settings ▸ Privacy section, editor),
  `AppController.applyProxy` (runs with Shields, before any page loads), and a hint on error pages.

## 2026-12-17 — Leaked password check (Claude)
- **Asked:** the next privacy idea (sixth on the list).
- **How:** Have I Been Pwned's Pwned Passwords range API, as Firefox, 1Password and Bitwarden use it. Each password is
  hashed with SHA-1 on the Mac and only the hash's first 5 characters are sent; the answer lists every leaked hash with that
  start (about 800), and the match is made locally. `Add-Padding: true` makes every answer about the same size, so watching the
  traffic says nothing either. Ephemeral `URLSession` (no cookies or cache), a plain `Wisp` user agent, one request per distinct
  prefix, 6 at a time; any failure fails the whole check, so a partial run never reads as "none leaked".
- **Only when asked:** a Check Now button in Settings ▸ Passwords (which is behind Touch ID). Nothing is sent on launch, on
  save or in the background. Rejected for now: checking each new password as it's saved (it would contact the service without
  a click; could be a setting later).
- **Kept in memory only, by hash:** the result is the leaked hashes and the checked hashes, so a password changed since the
  check shows as "changed since" rather than safe. Nothing about leaks is written to disk.
- **Where:** parsing in `BrowserCore/Passwords/PwnedPasswords.swift` (no CryptoKit there, which BrowserCore keeps for
  verification codes), hashing and the request in `Features/Passwords/PasswordLeakCheck.swift`, state in `PasswordManager`
  (`leakCheck`, `timesLeaked`), UI in `Shell/Settings/LeakCheckSection.swift`, the badge and the editor warning.
- **Rejected:** Apple's own breach check (Passwords app, iCloud Keychain only, no API for other apps); downloading the whole
  list (tens of gigabytes); a paid HIBP key (the password range API is free and needs none).

## 2026-12-17 — Who's tracking this page (Claude)
- **Asked:** the next privacy idea (fifth on the list suggested on 2026-12-16).
- **What it shows:** the Shields panel lists the companies whose requests Shields blocked on the current page, most first, with what
  they do (ads, analytics, social, session recording, ad profiles) and a count. Four rows, then "Show more" up to ten and a line for
  the rest. The page's own site is labeled "This site"; unknown sites show by name.
- **Only what was blocked:** WebKit tells Wisp about blocked loads (the same private delegate call that counts them, behind its
  `responds(to:)` check), but not about third-party requests it let through. Listing allowed trackers would need watching every
  request, which WebKit's public API doesn't offer, so the panel says nothing when Shields are off.
- **Company names come from a hand-written table** (`BrowserCore/Shields/TrackerCompanies.swift`, 125 sites, 66 companies) of
  public ownership facts. Rejected: bundling DuckDuckGo's Tracker Radar or Disconnect's entity list, whose licenses (CC BY-NC-SA
  and similar) limit commercial use and would add a dependency to keep updated. A test checks every key is a registrable site.
- **Costs almost nothing:** each blocked request adds to a small per-tab dictionary (at most 200 sites); grouping and the table
  lookup run only while the panel is open. Never saved: it goes when the page or tab does. Settings ▸ Most blocked reuses the
  table to name companies.
- **Cookie banners get their own kind** ("Cookie banner"): on cnn.com the cookie-banner filters blocked OneTrust, which isn't
  tracking, and "Ad or tracker" would have been wrong. Consent tools (OneTrust, Cookiebot, Usercentrics, Didomi, TrustArc,
  Sourcepoint) are listed under it.
- **No scroll view in the panel:** a scroll view kept a scroller gutter that pushed the counts out of line, so the expanded list is
  capped at ten rows instead.

## 2026-12-17 — Touch ID lock for Spaces and private windows (Claude)
- **Asked:** the next privacy idea. Defaults chosen without asking, since they follow password managers' lock.
- **Where:** the rules in `BrowserCore/Lock/AppLock.swift` (`AppLockState`, `LockSettings` in `BrowserSettings.lock`,
  `Space.isLocked`), the AppKit side in `Shell/Lock/AppLock.swift`, the cover, Settings section and window hooks in `Shell/Lock/`.
- **One lock per Space, shared by every window**, and one for all private windows together: unlocking Work in one window opens
  it in all of them. Everything starts locked at launch. Touch ID is `OwnerCheck` (the passwords' check), so a Mac without Touch ID
  asks for its password.
- **Locks again** when the Mac locks or sleeps, fast user switching, or after Wisp has been in the background for the chosen time
  (right away, 1, 5 (default) or 15 minutes, or only when the Mac locks). A timer locks while Wisp is still in the background, so
  Mission Control shows the cover; coming back also checks the time, since timers can be late across sleep.
- **What the cover hides:** the whole window (sidebar too), window title (the Space's name instead), Handoff, tab search from any
  window, ⌘W (beeps instead of closing a tab you can't see), and keys go nowhere. **Not hidden:** sound keeps playing (a lock after
  5 minutes away shouldn't stop your music), History, Rewind's page and the mini player.
- **Turning a lock off asks for Touch ID** (Space editor, Settings); turning one on leaves it open for now. A first private window
  opens unlocked, since there's nothing to hide yet.
- **Costs nothing when unused:** AppLock only listens for app and screen events while something is lockable.
- **Rejected:** locking a Space every time you leave it (too many prompts when switching often), and a Wisp-only PIN (another secret
  to remember; the Mac's own password is the fallback).
- **Nothing floats over the cover (added after trying it in the app):** the saved-password suggestion is a child window, so a
  SwiftUI cover can't hide it, and it showed the account's email over the lock. `WispWebView` now tells features when a page loses
  typing focus or its window is covered (`addPageLeaveHandler`), and the password menu and save prompt hide on it. Rejected: ordering
  out every child window of the browser window when covering (AppKit can bring ordered-out children back with their parent) and
  wiring each feature into Shell's cover (Shell would have to know every floating window).
- **Deleting a locked Space asks for Touch ID** after the usual alert: it destroys tabs only you can see.

## 2026-12-17 — Forget a site when its last tab closes, for sites you pick (Claude)
- **Asked:** the next privacy idea. The user chose sites they pick over Cookie AutoDelete's "every site except a keep list",
  which signs you out of everything and surprises people.
- **Where:** the rules in `BrowserCore/Cleaner/ForgetOnClose.swift` (`BrowserSettings.forgetOnCloseSites`), clearing one site's
  WebKit data in `WebsiteDataCleaner.forget(sites:in:)`, the coordinator `Shell/Forget/SiteForgetter.swift`, the switch in the
  Shields panel and the list in Settings ▸ Privacy.
- **By registrable site**, unlike site permissions' exact site: forgetting means signing out, and sign-in lives in cookies on the parent
  domain and sibling hosts. Never joined across a shared suffix like `github.io` (`LoginSite.site(forHost:)`).
- **Only when something closes** (a tab or a window), never when a tab merely leaves the site: a sign-in through another site
  (shop → accounts.google.com → shop) would otherwise wipe the shop's cookies halfway. A tab that left the site is caught at the
  next close. Waits a second so closing several tabs forgets once. Side apps and mini windows count as open.
- **What goes:** cookies, site data and cache in every profile kept on disk (isolated Spaces too), History pages (with their remembered
  words), Rewind moments, and Reopen Closed Tab entries for the site. **What stays:** bookmarks, saved passwords, downloads, site
  permissions and per-site settings, which you chose to keep.
- **Quit or crash:** every listed site is checked five seconds after launch, so one still on disk from last time goes then.
- **Rejected:** forgetting every site by default (Cookie AutoDelete) and a timer after closing; both can be added later as options.
- **Found in the app (2026-12-17):** turning it on for the page you're on must count as a visit (`SiteForgetter.siteAdded`), or the
  first close forgets nothing because the page loaded before the site was on the list.

## 2026-12-16 — Site permissions: Always and Never per exact site (Claude)
- **Asked:** Allow once, Always and Never for camera, microphone and location, remembered per site, with a page to review them.
  Before, Wisp asked for the camera and microphone on every visit.
- **Where:** rules and storage in `BrowserCore/Permissions/SitePermissions.swift` (`BrowserSettings.sitePermissions`), the WebKit side in
  `TabWebController.permissionDecision`, the question and views in `Shell/Permissions/`.
- **One exact site, not its subdomains** (unlike Shields' list): `user.github.io` belongs to someone else than `github.io`. Another
  port is another site. Plain http is never remembered, except on this Mac (localhost), since anyone on the network could pose as it.
- **Who's asking comes from the frame's own origin**, never from `webView.url`: that changes as soon as the next page starts loading,
  so a page could have started opening a trusted site and used its Always.
- **Another site's frame is asked about every time**, with both names in the question, and gets no row in the Shields panel. Always
  covers the site itself only; Never on the page covers its frames too.
- **Camera and microphone together:** allowed only if both are Always, refused if either is Never (WebKit can't grant half).
- **Private windows** follow Never but not Always, and save nothing.
- **Never means now:** picking it stops a camera or microphone in use on that site in every window. WebKit has no such call for
  location, so that applies from the site's next request.
- **Location needs macOS 27** (`webView(_:requestGeolocationPermissionFor:initiatedBy:)`, public API) and Xcode 27's SDK, behind
  `#available` and `#if compiler(>=6.4)`. On older versions location is left as it was. The private delegate method was rejected.
- **Shared by all Spaces**, isolated ones too, like Shields' site list. Web apps ask for themselves.
- **Found in the app (2026-12-17):** Wisp's camera and microphone question had never run. The handler's Swift name was
  `webView(_:requestMediaCapturePermissionFor:initiatedByFrame:type:) async`, which Swift turns into an Objective-C selector
  WebKit doesn't look for, so WebKit showed its own two-button prompt. Its Swift name is `decideMediaCapturePermissionsFor:initiatedBy:type:`
  (WebKit's `WK_SWIFT_ASYNC_NAME`). `SitePermissionWebTests.webKitFindsTheMethods` now checks the selectors, since calling the
  Swift method directly, as the other tests do, can't catch it.
- **Saved as plain strings, skipping unknown ones,** so a permission added by a newer Wisp can't make an older one drop every Never.
- **Rejected:** a "remember" checkbox (two steps for the common case), and showing all three rows on every site in the Shields panel
  (clutter: only what the page asked for, or already has an answer, is listed).

## 2026-12-16 — Global Privacy Control (Claude)
- **Asked:** pick a privacy feature to add; the user chose Global Privacy Control (GPC).
- **WebKit does it on macOS 27:** `WKWebpagePreferences.globalPrivacyControlEnabled` (public API) sends `Sec-GPC: 1` with the page,
  its frames and their requests, and sets `navigator.globalPrivacyControl`. Set for every navigation in `decidePolicyFor`, so a
  change reaches open tabs on their next page load, and on the configuration's default for web views without a tab (page watch).
- **Older macOS gets the `navigator` value only**, from a page script in every frame (`GlobalPrivacyControl.userScript`). Public API
  can't add a header to every request. Rejected: cancelling and reloading each page with the header added (slower on every click,
  loses form posts, and still misses frames and subresources).
- **On by default**, like Wisp's other privacy settings, and shown in setup and Settings so it's a visible choice. Existing users get
  it too. Not tied to Shields: turning Shields off for a site that breaks doesn't mean you agree to your data being sold.
- **Still builds with Xcode 26:** the calls are behind `#if compiler(>=6.4)` as well as `#available`. Such a build uses the script on
  every macOS, so release builds should use Xcode 27.
- **Not covered:** web apps (their own processes, which don't read Wisp's privacy settings) and the few requests Wisp itself makes.
- **Cost:** nothing on macOS 27 beyond setting one flag per page load; a five-line script per frame before it.

## 2026-12-16 — The discreet card vanishes away from the pointer (Claude)
- **Asked:** off the card, it should disappear so nothing of it can be seen, and come back when the pointer returns to its spot.
  Replaces "Clear under the pointer, faint at rest" in "Discreet chat and notes".
- **The slider now sets how see-through it is while it shows** (starts at 0.92). Saved under a new key, `shownOpacity`: the old value
  meant how faint it got at rest and would leave the card unreadable.
- **Just opened, it stays until the pointer has been on it once.** Opened from a menu or the keyboard, it would otherwise seem to do
  nothing, and nobody would know where to point. With VoiceOver on it never hides: there's no pointer to bring it back.
- **Vanishing gives the keyboard back to the page**, so nobody types into notes they can't see. Coming back, click to type again:
  taking the keyboard on hover would steal it whenever the pointer passes by.

## 2026-12-16 — ChatGPT through the installed Codex CLI (Codex)
- The assistant now offers ChatGPT alongside Apple Intelligence and Claude. The local model remains the default
  and the only choice in private windows. Switching clears the conversation and cancels pending replies.
- Wisp runs `codex login status` before each question and accepts only a ChatGPT login. Codex owns the sign-in.
  Wisp passes no API key and doesn't manage tokens. Using the API directly would require separate credentials and billing.
- Each question uses [Codex non-interactive mode](https://developers.openai.com/codex/noninteractive/) in a fresh
  empty folder, with ephemeral sessions, read-only sandbox, user config ignored, and shell, search, apps, plugins,
  hooks and memories disabled. No persistent helper or new library. The CLI version and managed policy can affect behavior.
- `RemoteChatPrompt` shares the existing Claude page and chat limits. The message travels over standard input.
  URL credentials, query, fragment, local memory commands, facts and browser plans stay out of the prompt.
  Title and page text can still contain private data. Only the final agent message of a successful turn appears.
- The orb uses a direct choice instead of toggling between two providers. ChatGPT uses Codex limits and model selection.
  It's a new Wisp conversation, independent of history on chatgpt.com.

## 2026-12-16 — Discreet chat and notes (Claude)
- **Asked:** a discreet option that makes the chat or notes much smaller and very transparent.
- **A different way to draw `sidePanel`, not a second panel.** Menus, shortcuts, "/" and "Add selection to note" work unchanged, the
  conversation and notes are the same ones, and a closed card costs nothing. While it's on, the chat opens in it instead of the orb.
- **Clear under the pointer, faint at rest.** Pictures showed that small faint words over a page's own words can't be read at any
  setting worth calling transparent. So pointing at it makes it solid (0.92) and leaving fades it to the user's setting. While the
  slider moves it shows the real setting.
- **A plain fill, not `.wispSurface`.** Glass and blur draw the eye more the clearer they get, and cost compositing over the page.
  The one floating surface that doesn't use it.
- **Place is kept from the bottom right corner**, so it stays in its corner when the window changes size. One card for all windows.
- **Left out of the card:** highlights, videos, copied text and the chat's small print (the tooltip on the field has it). Highlights
  opens the side panel. Rejected: a separate floating window (would cover other apps and needs its own focus rules).

## 2026-12-16 — Claude in the chat, through the user's own Claude Code (Claude)
- **Asked:** choose between Apple Intelligence and Claude in the chat, with Claude on the user's Claude plan, not an API key.
- **How:** `ClaudeCode` (Features/Assistant/Claude) runs the installed, unmodified `claude -p` once per question and reads its
  `stream-json` output. Anthropic's help center says `claude -p` signed in with a plan draws from that plan's limits. No new
  dependency, nothing running between questions, and it works on macOS 15 too (Apple's model needs 26).
- **Wisp never touches the sign-in.** Anthropic doesn't let other apps offer Claude.ai login or handle its tokens, so signing in is
  `claude auth login` in Terminal. Don't add a sign-in button or read Claude Code's Keychain item. API keys in Wisp's environment
  aren't passed on, so a question can't be billed to one by surprise.
- **Open question before a public release:** the same rules say apps for other people should use API keys unless Anthropic approved
  otherwise. Fine for the owner's own use; see RELEASING.md.
- **Only a question and an answer:** no tools, hooks, plugins, MCP or CLAUDE.md (`--tools ""`, `--safe-mode`, `--strict-mcp-config`),
  no transcript on disk, low effort for speed, and Claude Code's own choice of model. Page text can't make it do anything.
- **What's sent:** the question, this chat, and the page's title, address (without query) and text, over standard input: arguments
  are visible to other apps. **Not sent:** tab titles from plans, remembered facts, and anything said to Apple's model
  before the switch (switching starts a new chat about the same page).
- **Stays on the Mac whatever is picked:** private windows, plans for browser actions, tab and download names, tidy, compare, quizzes,
  Explain simply, Reader's summary card, memory.
- **Rejected:** an API key (billed apart from the plan); claude.ai in a side app (uses the plan, but isn't Wisp's chat and can't
  read the page); one long-running process (faster follow-ups, but hundreds of MB while idle).

## 2026-12-16 — The assistant is an orb in the page's corner (Claude)
- **Asked:** a glowing, hazy, jelly-like orb in the top corner that moves when idle, helps when clicked, and when done divides a
  piece of itself off into the answer. The user first asked for pacing side to side while it works, then for a better thinking motion.
- **Thinking:** the orb opens into three equal drops that swing round and fuse again, every 2.4 s. It stays in its corner, and it
  leads into the answer: thinking is coming apart and together, answering is one piece staying apart. Rejected: pacing (over the
  page's own buttons, and it reads as waiting, not thinking); small beads circling a whole orb (looked like crumbs at this size).
- **How:** `BrowserCore/Assistant/Orb/` has the steps (`OrbState`), the motion (`OrbBody`, springs, no drawing) and the place
  (`OrbPlacement`); `DesignSystem/Brand/WispOrb` draws it (shapes blurred and cut at half, so near ones melt together);
  `Shell/Assistant/Orb/` is the button, field and card. The words are the window's one `AssistantChat`, shared with the side panel.
- **While it's on, it answers** questions from "?", page summaries and requests, instead of opening the side panel.
- **Pearl, not the gold and blue of ⌘T:** that glow is the command bar's only.
- **Trap, worth knowing anywhere:** setting an `@Observable` property and then changing another one in `withMotion` right after
  makes SwiftUI draw in the middle of the second change. A view can read the old value then and never hear of the new one. The
  empty field stayed out until the answer came, about one question in five. Animated change first, the rest inside or after it.
- **Cost:** it drifts at 15 frames a second, only in the window in front, never in Low Power Mode or Lightweight Mode. Tried and
  dropped: its own hosting view (no cheaper: 120 against 103 M instructions a second at 20 frames).

## 2026-12-15 — The session file leaves out sent forms (Claude)
- **Why:** WebKit's page state holds sent forms as plain text, passwords included (found while building Rewind, below), and
  `session.json` stored it as is for every open tab. The user agreed to fix it.
- **What:** `SessionFile.save` passes each state through `SavedPageState.withoutSentForms`, off the main thread. Launch saves
  once, so a file from an older version is replaced.
- **The cost:** after a relaunch, a page with a sent form is gone from Back, and a tab showing a form's result reloads by its
  address. A state with no sign of a form is kept untouched, even if its format is new. One that can't be read is dropped.
- **Typed text that wasn't sent stays,** as before: it's about open tabs, it's how half-written text comes back, and WebKit
  never includes password fields or `autocomplete=off` ones (tested). Rewind, which keeps states for weeks, drops it.
- **Trap:** WebKit marks every page with a field in it, touched or not, and lists untouched text fields with a "0". The first
  version went by the marker and took the whole page state from 7 of 15 real tabs. `hasTypedText` reads the count.

## 2026-12-15 — Rewind: slide back to your tabs as they were (Claude)
- **Asked:** the user asked for it after ideas you know; it was the showpiece among the selling points pitched that day.
- **What:** `BrowserCore/Rewind/` (`RewindRecorder`, `RewindPolicy`, `RewindDatabase`, `SavedPageState`), `Shell/Rewind/`. Page:
  `AppPage.rewind`; tool `WispTool.rewind`; switch `conveniences.rewind` (on) and `rewindKeep` (a month).
- **It reuses the session save's snapshot,** so browsing costs nothing new on the main thread. No timers.
- **When a moment is kept:** once a minute at most when tabs change, every ten minutes for scrolling alone, and always just
  before tabs close that no moment has yet. Thinned to one per quarter hour after a day and one per hour after a week; the
  fullest of each stays, because people look for what they had before closing it. 100 MB at most.
- **WebKit's page state holds sent forms as plain text, passwords included** (checked with a test page). A month of those is
  not acceptable, so `SavedPageState` takes out pages with a sent form or text you typed, and sensitive ones. The format is
  undocumented: whole entries are only ever removed, and anything unexpected drops the state, so the tab comes back by its
  address. `SavedPageStateWebTests` checks it against the real WebKit. `session.json` had the
  same problem (entry above).
- **Its own SQLite file,** owner-only, with page states stored once and shared. Rejected: JSON per moment (a month would be
  hundreds of MB), tables in `Library.sqlite` (different lifetime, and secure delete would slow history).
- **Clearing history clears it:** by time, by page and by site, with `secure_delete` and an emptied log. Turning it off deletes it.
- **Going back is undoable:** now is kept first, and nothing happens if that fails. Tabs that are the same then and now stay
  as they are, so they don't reload. Busy tabs (calls, unsent text) ask first. Deleted Spaces return, signed out if they had
  their own data.
- **Every bar is equally wide** instead of time to scale, so nights take no room.
- **Rejected:** pictures of pages (much more private, and big); private windows; a default shortcut (it can be set in Settings).
- **Trap:** a SwiftUI drag on empty space moves the window instead, so the timeline's drag is an AppKit view (`ScrubArea`).

## 2026-12-15 — Ideas you know: pages show what you've met before and what's new (Claude)
- **Asked:** the user wanted a unique selling point and picked "the browser that knows what you know". Quizzes from open
  tabs are in Chrome and Dia now, so study tools alone no longer set Wisp apart. First version on purpose: underlines, a
  hover card and a count of new ideas.
- **What:** `BrowserCore/Ideas/` (`IdeaTerm`, `IdeaLibrary`, `PageIdeas`), `Features/PageMemory/IdeaScripts`, `Shell/Ideas/`.
  Switch: `ConvenienceSettings.knownIdeas` (Settings ▸ Tools ▸ Ideas you know, on). Tool: `WispTool.newIdeas`.
- **Only things you did on purpose count:** saved flashcards, terms Explain simply explained, short highlights. Longer
  highlights show up with ideas they mention. Having read a page doesn't count: saying "you know this" wrongly is worse than
  saying nothing. The wording is "met", not "know".
- **A page can't find out what you know.** Marks are drawn in a closed shadow root from Wisp's own content world, never in
  the page's text, and the layer is there whether or not anything matched (otherwise a page could list one word and look).
  The card is native. A test compares what a page sees with and without matches. Rejected: wrapping the words (as highlights
  do) and the CSS Custom Highlight API, which pages can both read.
- **New ideas come from the page's own emphasis** (bold, definitions, links in the text) used at least twice, the top six.
  Rejected: the on-device model (slow on every page, needs macOS 26), counting every unknown word (half the page is "new").
- **Only the first mention is underlined,** and everyday words never are, so pages stay readable.
- **All Spaces' decks count:** they're one person's knowledge, though review stays per Space.
- **The count is a chip, not an address-bar button** (three at most there). It shows once per page, with two or more known
  ideas and something new, and leaves after 12 s. "/" ▸ What's new to me here brings it back.
- **Explained terms are kept** in `explained-ideas.json` (owner-only, 1,000 at most) because they weren't anywhere. They name
  the page, so clearing history, removing a page from it, Clean your soul and turning the switch off forget them.
- Skipped pages are `PageTextPolicy`'s: private windows, banks, mail, health, Shields-off sites.
- **`IdeaTerm.words` exists twice** (Swift, and `fold`/`stem` in the script). `foldsWordsTheSameWayAsSwift` holds them together.

## 2026-12-15 — Every tool's switch on one page, Settings ▸ Tools (Claude)
- **Replaces** the Features, Power tools and Study sections of Settings (2026-11-29, 2026-11-30).
- **Asked:** the user found it confusing where to turn features on, and agreed to one page. Which of the three pages a
  switch was on came from when it was built, not from anything a person could guess.
- **What:** `ToolsSettingsPane`, in the Mods store's groups (`ModToolGroup.settingsTools`), plus the built-in features and
  four helpers that only had a switch (`ToolHelper`: reading spots, text in images, citations, due dates). `SettingsTool` is
  a row: a feature or a helper. A test checks every switch is on the page exactly once.
- **Rows start closed.** Everything showing would be about 150 rows. A closed row has the name, what it does and the switch.
- **Links name a tool, not a page:** `SettingsEntry.tool`, `SettingsNavigation.tool`, `BrowserWindowModel.showSettings(for:)`.
  The page opens that row and scrolls to it. The old page names still work in Settings' search.
- **Passwords, Bangs and Proton VPN** have their switch here and a link to the section with the rest.
- **"Needs the Assistant, which is off."** Quiz me and Explain simply are on from the start and the Assistant isn't, so
  their switches looked on while nothing worked (`isWaitingForAssistant`).
- **The Mods store keeps its Tools.** The first proposal was to leave only looks and sounds there, but tools in the store
  were the user's own request (2026-12-07) and both flip the same switch, so they can't disagree.
- **Traps:** an `.id` on a form row can't be scrolled to (the form style takes its rows apart), so the id is on a view
  inside the row. The form pads each row by 8 pt, so the row's button reaches over that padding to be clickable edge to edge.
- **Rejected:** a search field on the page (Settings' own search opens the tool); one row open at a time (closing a long
  one above moves the row you clicked away from the pointer).

## 2026-12-15 — Pinned tools come first in the Tools menu, in every Space (Claude)
- **Asked:** the user agreed to pinning, which settles the one Tools menu's trade-off (a Space's own tools can't suit
  everyone).
- **What:** `BrowserSettings.pinnedTools` (in pin order, eight at most), `PinToolButton` on rows in the Tools menu and the
  "/" list. Pins lead their group (This page or Any time) instead of getting a group of their own, so "Open a page first"
  still covers the ones that need a page and the menu doesn't grow.
- **Room:** a group shows six tools unless more are pinned (`ToolsMenuList.groupLimit`); pins push out the Space's own
  suggestions from the end. Without the cap three pins made the menu 501 pt tall.
- **A button, not a right-click menu:** it shows itself when you point at a tool. Wisp's right-click menus are also
  drawn by the window's pop-up host, which shows one card at a time, so one can't open from inside this card.
- **The pin sits over the row's button, not in it,** so it neither runs the tool nor closes the menu, and works while the
  row is dimmed.
- **Off tools** have no pin in search (pick one to turn it on first). Turning off a pinned tool hides it and keeps the pin.
- **Not pinnable:** the panic button, Settings and Show all tabs, which are always in the menu.
- **Rejected:** pins per Space (more to keep track of; pins are for what you want everywhere); dragging to reorder (unpin
  and pin again does it; add it if asked).

## 2026-12-15 — One Tools menu instead of ⚡ and "…" (Claude)
- **Replaces** "Quick menu: study and developer tools in one two-column card" (2026-12-01) and the quick settings panel
  behind "…" (2026-11-29 and "Quiet chrome", which rejected joining them).
- **Asked:** the user found it confusing which little menu did what, and agreed to merge them.
- **What:** `ToolsMenuCard` (`Shell/Views/ToolsMenu.swift`), four groups in a 2 × 2 grid: This page, Any time, Switches
  (`ToolsMenuSwitches`), Look (`ToolsMenuLook`), then All tools, All tabs and Settings. One ⚡ button (`ToolsMenuButton`)
  where "…" was, in all three sidebars and the tab bar; ⌥⌘T is unchanged. `ShortcutAction.quickMenu` keeps its case
  name because changed shortcuts are saved under it.
- **Why the old objection no longer holds:** "a panel inside a menu needs two clicks". Nothing is nested: switches and
  tools are on the same card.
- **Tools follow the Space's place** (`SpacePlace.menuTools`, `ToolsMenuList`), ten at most. Study keeps the old
  menu's list as it was; Dev has the developer tools; Everyday gets Reader, Translate, Screenshot and so on, which
  neither menu had. When some are off, everyday and study tools fill in, never dev tools.
- **Trade-off:** study tools in an Everyday Space, or the Web Inspector outside a Dev Space, are now in All tools
  ("/") rather than one click away. Pinning would bring them back (proposed, not agreed yet).
- **"Open a page first"** is said once, beside the heading, instead of on every row. The Panic button is always there.
- **Rejected:** all ~17 old tools plus the switches (too tall, the problem again); tools in one column and switches in
  the other (tried: 472 pt tall with the right side half empty; the grid is 404 to 437); keeping ⚡ in the top row (the
  slim sidebar has no room there, so ⌥⌘T opened nothing, and settings are expected at the bottom).

## 2026-12-15 — Search lists tools that are off and turns them on (Claude)
- **Asked:** turning features on is confusing, spread over a little menu, quick settings and Settings. The user picked
  this as the first step. Proposed next, not agreed yet: one Tools menu instead of ⚡ and "…", one Settings ▸ Tools
  page for every switch, and tools people can pin.
- **What:** `ToolStatus` (BrowserCore: `ready`, `off`, `needsPage`) replaces a yes/no in search. `ToolSearch.rows` builds
  the command bar's tool rows; `CommandSuggestion.tool` carries the status. Picking an off tool calls
  `BrowserWindowModel.turnOn`, which switches on exactly what the tool depends on (`BrowserSettings.turnOn`: features,
  the assistant feature's own mode, a small helper) and then opens it. Nil status means "not here": private windows for
  tools that keep things, assistant tools before macOS 26.
- **Why:** a hidden tool looks like a missing one. The command bar is where people already type names.
- **Plain words stay quiet:** at most one row that can't run yet, three letters or more, matching by name or keyword.
- **The Assistant is opt-in,** so a row that would turn it on says so before it's picked.
- **No page in front:** turning on Reader keeps the bar open and its row changes to "Open a page first" (notes float over
  pages, so there'd be nowhere to say it on the start page). In "/", those rows come last: grouped with the rest they
  filled the start page's first screen with rows you can't pick.
- **Proton VPN** turned on from search opens its settings; it doesn't connect, since that changes the whole Mac.
- **"/" scrolls** past nine rows. Rows sliding under a still pointer don't take the selection from the arrow keys.
- **"Dark mode for websites"** flips what the page in front looks like (`DarkPagesPolicy.toggled`), whatever the setting.
- **Rejected:** showing off tools in the quick menu and menu bar too (search is enough to find them; those stay short);
  a confirmation before turning on (one switch, easy to undo).

## 2026-12-15 — The Mods store shows what each mod does, moving (Claude)
- **Asked:** make the store "cooler, like an actual store, not static and boring". It was rows of ink symbols on gray
  tiles with one still banner.
- **What:** every mod has a drawn picture of what it does (`Shell/Mods/Scenes/`, `ModScene`): scenery for ambience, a
  page half through the lens for filters, a keyboard being typed on, tabs popping open, each tool doing its job.
  Discover is a spotlight that turns through five of the day's mods (`ModCatalog.spotlight`), "Picked for you"
  (`BrowserSettings.suggestedMods`), fanned collections, a soundboard, and sideways shelves of picture cards. Product
  pages open with the picture big: drag a filter's line, type in a field to hear keyboard sounds. Surprise Me opens a
  mod you don't have. Get's ring fills. Installed keeps the dense rows, because managing isn't browsing.
- **Color** stays inside the pictures, and only where the mod is about color or a place; everything else is ink on
  neutral (the user dislikes gradient icon tiles). Tiles (`ModArtwork`) are unchanged.
- **Cost:** pictures are vector, drawn from a time `t`; a still is one drawing. Only the spotlight or product picture
  in view and the card under the pointer run a clock (30 fps). It stops when scrolled away, in a background window,
  with motion off, Reduce Motion or Lightweight Mode. No images ship, nothing exists until the store opens.
- **Gotcha:** `onScrollVisibilityChange` on the spotlight never reported it leaving (it sits in a `LazyVStack`, which
  kept it animating unseen), so the store's scroll view says whether the top is in view (`modStageInView`).
- **Cards and the spotlight open with buttons,** not `onTapGesture`: they take keyboard focus and work with VoiceOver.
- **Rejected:** ratings, "top charts" and install counts (Wisp doesn't collect them, so they'd be made up); shipped
  screenshots or video (download size, light and dark copies); every card moving at once (CPU, and restless).

## 2026-12-08 — The VPN switch keeps what you asked for, and the status is smoothed and re-checked (Claude)
- **What:** `BrowserCore/VPN/VPNSwitch` holds the request until macOS gets there (a start asked for while it's
  turning off goes out once it's off; the switch and shield show the request from the tap). `ProtonVPN.observe`
  shows "connecting"/"turning off" after 150 ms unless replaced (on and off at once), skips status reads within
  0.5 s of a callback or command, re-reads 0.5 s after every change and then every second while it's changing or a
  request waits (a request unanswered for 3 s ends on macOS's status), and listens afresh if macOS reports the
  connection invalid. No "VPN is off" card when a start is already queued.
- **Why (measured with Proton VPN 6.x on this Mac, 2026-12-08):** a start sent while it was turning off reported
  "connecting" and "disconnecting" in the same instant and was otherwise ignored; stopping mid-connect sat in
  "disconnecting" for about 10 s; `SCNetworkConnectionGetStatus` trails the callback by up to about 0.1 s, and Wisp
  read it on every activation and panel open, so a read in that gap could stick a wrong state with no callback to
  fix it. Wisp's own `turnOn` also dropped taps unless the status was exactly off, so the switch snapped back.
- **Checked:** the real `ProtonVPN.swift` compiled into a scratch program against Proton's real profile: on/off with
  `refresh()` every 30 ms showed off → connecting → on → turning off → off, one card each; on, off mid-connect, on
  again showed connecting → turning off → connecting → on, with no off card flash.
- **Rejected:** polling instead of callbacks (costs something all the time); a longer blip delay (the shield would
  lag real changes).

## 2026-12-08 — Mod sounds never touch the audio engine on the main thread (Claude)
- **Asked:** Wisp "stops responding after I start typing sometimes".
- **Found:** a sample taken during a CPU spike (15:32) had the main thread in the keyboard-sound key monitor for
  2.27 of 2.28 s: `ModsController.installKeyMonitor` → `ModSoundPlayer.play` → `AVAudioPlayerNode.play()` →
  `TimeInTheNearFuture` → `AVAudioClock awaitIOCycle`, which waits for the output device's next I/O cycle.
- **What:** `Features/Mods/ModSoundEngine.swift` owns the engine, nodes and buffers on one serial queue
  (`@unchecked Sendable`, every var queue-confined). `ModSoundPlayer` keeps its API and only hands sounds over.
  Engine start, pause and restart after a configuration change also run there. At most 2 sounds may wait on the
  queue; past that, while the device is stuck, clicks are dropped, so nothing piles up and plays late in a burst.
- **Rejected:** `play(at:)` with a computed host time (still talks to the engine's clock on main); a timeout
  (AVFAudio has none for this call).

## 2026-12-08 — The Keychain is never read on the main thread (Claude)
- **Asked:** why Wisp sometimes spikes, shows the spinning wheel and stops responding.
- **Found:** a live `sample` right after launch had the main thread blocked for the whole sample in
  `TypedTextVault.keychainKey()` → `SecItemCopyMatching` → securityd, called from
  `conveniencesDidFinishPage` (the first page finishing while a typed-text file exists). SecurityAgent was up with a
  Keychain prompt. `LAContext.interactionNotAllowed` doesn't stop prompts for items in the login (file-based)
  keychain, which is where the item lives, so "no prompt" didn't hold and the read waited for the answer.
- **What:** `TypedTextVault` reads its file, gets the key and decrypts in detached tasks. `drafts(for:)` is async;
  `save`/`remove` change memory at once and are replayed on top of the file when it opens; the scheduled write waits
  for the file to be open. `flush()` at quit writes only if the file is open and the key is in hand. The password
  vault already read its key in a detached task.
- **Rule:** any `SecItem*` call goes off the main thread. A prompt can't be ruled out for login-keychain items.
- **Rejected:** moving the item to the data protection keychain (`kSecUseDataProtectionKeychain`): it needs a
  keychain access group, so a provisioning profile, which local and Developer ID builds don't carry yet.

## 2026-12-12 — Spicetify Marketplace: themes and snippets live from GitHub, translated for the web player (Claude)
- **Asked:** "Just import the entire library of everything like snippets and extensions and everything into it."
- **What:** the Spotify themes page reads the same sources as Spicetify's Marketplace app when it opens (snippets.json,
  the official themes' manifest, GitHub repos tagged `spicetify-themes` and their manifest.json, the Marketplace's
  blocklist) and lists every theme and snippet. A theme's color.ini and user.css are downloaded on Get and become the
  imported theme; a snippet is kept whole as a page style for open.spotify.com (several can be on).
- **Class map:** Spicetify themes target readable class names that only exist on the desktop app after Spicetify
  rewrites it. The web player has the same scrambled names, so `SpicetifyClassMap` reads spicetify-cli's css-map.json
  backwards and writes each known `.readable` as `:is(.readable, .scrambled…)` (same specificity). Measured on the
  live web player: the main frame's names (now-playing bar, track rows, entity header, top bar, library, cards, play
  button) all matched. The original CSS is kept and translated again with the newest map every time the Marketplace
  loads, so installed looks follow Spotify's renames.
- **This reverses part of "built in, not a store" for Spotify CSS only:** it's CSS on one site, it can only change how
  Spotify looks (worst case: hide things, or load an image from the author's host, as on the desktop), it's what the
  user asked for, and it's fetched only when they open the page. Nothing is bundled, so Wisp redistributes no one's
  theme.
- **Rejected:** extensions and custom apps (JavaScript calling `Spicetify.Platform`, the player and React internals
  the web player doesn't have; a shim would be a reimplementation of the desktop app, and Wisp doesn't run strangers'
  scripts on a signed-in page); theme scripts (`include`, flagged on the card instead); bundling the catalog (stale,
  licenses vary per repo); a page script that adds readable classes to elements at runtime (costs CPU on every DOM
  change; rewriting the CSS once costs nothing on the page).
- **Network:** an ephemeral session, no cookies, https only, 2 MB per file, GitHub's unauthenticated search (10 a
  minute, 100 repos a page behind Show More Themes).

## 2026-12-12 — Styled Spotify themes are Wisp's own CSS on stable hooks, not ports (Claude)
- **Asked:** "Make it like actual cool ones like turntable and retro and spotify tui and those ones".
- **What:** four built-in themes that add a look on top of their colors: Turntable, Retrowave, Terminal, Floating.
  Their CSS (`SpotifyThemeStyles`) rides in the effect's `userCSS`, the same slot an imported user.css uses, so
  nothing new in the model, settings or page script.
- **Why original, not ported:** the popular Spicetify themes target the desktop app's class names and lean on
  theme.js; on the web player most of their rules match nothing. Wisp's versions borrow the idea (a record, a
  synthwave grid, a TUI, floating panels) and hang every rule on ids, `data-testid`s, Encore classes or tags.
- **Playing state:** read from the play button: its pause icon's path prefix (any language) or the English label,
  two separate `body:has()` selectors because `:has()` can't nest. No script, so nothing to keep in sync.
- **Motion:** only inside `prefers-reduced-motion: no-preference`; the record is `paused` until a song plays.
- **Rejected:** web fonts (a network request on every Spotify load), so system fonts only (Futura, Iowan Old Style,
  SF Mono); rounding card art in Floating (artists are circles and nothing stable tells them apart).

## 2026-12-08 — Spicetify on the web player: color schemes and user.css as a mod kind, no extensions (Claude)
- **Asked:** "Add spicetify to the spotify web player".
- **What:** a sixth kind of look, `ModKind.spotifyTheme` ("Spotify themes", one at a time), whose effect is
  `.spotifyTheme(SpicetifyColorScheme, userCSS:)`. `BrowserCore/Mods/Spicetify/`: `SpicetifyColorScheme` reads
  `color.ini` the way Spicetify does (sections, `;`/`#` comments, hex or `r,g,b`), fills a missing key from a related
  one (`standIns`) before Spotify's own color, and makes the CSS; `SpicetifyTheme` is an imported theme (schemes, the
  picked one, `user.css` capped at 200 KB), kept in `ModSettings.importedSpotifyTheme` and listed as the mod
  `spotify.imported` (`ModSettings.look(id:)`/`looks` include it); `SpotifyThemeCatalog` has nine built-in schemes.
  Shell: `SpicetifyImporter` (open panel, reads `color.ini` and `user.css` from the folder, any case), the store's
  Spotify themes page has `SpicetifyImportCard`, the imported theme's page has a scheme picker, and tiles show
  `SpotifyThemeSample` (a mini web player in the scheme's colors; color is the point, as with filters).
- **How the CSS works:** the web player draws everything from Encore's variables on `.encore-dark-theme`
  (`--background-base`, `--text-subdued`, `--essential-bright-accent`, …). The sheet defines `--spice-*` and
  `--spice-rgb-*` (so a theme's user.css finds them) and points Encore's variables at them, `!important`, because the
  mods' style element comes before Spotify's stylesheets and Spotify loads more as you go. The fixed-black frame, top
  bar and player bar are reached by `#global-nav-bar`, `#Desktop_LeftSidebar_Id` and
  `:has(> [data-testid="now-playing-bar"])`. Plain links (`a { color: #fff }`) inherit instead, and Encore's
  `encore-internal-color-text-base/-subdued` get one more level of specificity, since Spotify pairs them with hashed
  white classes. Light schemes also recolor the cover-colored headers (inline `--background-base` layers in
  `#main-view`, `entity-header`, `topbar-content`), whose text Spotify paints white. Never Spotify's hashed class
  names: if Spotify renames a hook, that surface keeps Spotify's color and the rest stays themed.
- **Checked on the live site** (logged out, Wisp's browser pane, the generated sheet put in as `ModScript` would):
  Catppuccin Mocha and Paper on the home page and an album page; fixes for white links, track titles and album
  headers came from that.
- **Why not Spicetify itself:** Spicetify patches the desktop app's files (`xpui.spa`) and exposes internals
  (`Spicetify.Platform`, the player, React) to extensions. The web player is served by Spotify and can't be patched;
  rewriting its scripts would need intercepting https responses (not possible in WKWebView without private API), and
  extensions and `theme.js` would run downloaded code on a page you're signed in to. So themes are CSS only, the same
  promise as every mod. A theme's user.css partly works: rules on Spicetify's readable class names
  (`.main-nowPlayingBar-container`) only exist on the desktop app; the product page says so.
- **Rejected:** a separate Spotify setting outside Mods (two places for looks); themes as page styles (they'd mix,
  and two schemes at once make no sense); a Marketplace browser that downloads themes (hosting, review and network
  for a look; import covers people who want one); per-scheme dark/light detection from the name (luminance of `main`
  decides); Spotify's cover-colored headers on dark schemes (kept: they read fine and are part of Spotify's look).
- **Cost:** nothing until a theme is on; then ~4–6 KB of CSS (plus any imported user.css) in the mods' page script,
  which carries every sheet to every page (the page picks its own), so the 200 KB cap matters.

## 2026-12-08 — Compact sidebar: a strip of favicons, window buttons on the corner pill (Claude)
**What:** A `compactSidebar` setting turns the sidebar layouts' sidebar into a fixed 48 pt strip (`CompactSidebarView`): navigation, an address button (opens the command bar), "+", one favicon per tab, the Spaces as a column, and the bottom buttons. It replaces the sidebar both pinned and in the hover peek. It's a switch beside the layout picker, not a fifth layout card, because it applies to both sidebar sides.
**Why:** On small screens the full sidebar spends a lot of width on titles; the user asked for the Search browser's compact sidebar as an option.
**Update, same day:** the user asked for the buttons stacked like Search's, so the strip now draws its own (`WindowButtonsColumn`), and macOS's stay hidden while the strip shows (back in full screen). This reverses, for the compact strip only, the 2026-11-29 rejection of drawing our own traffic lights: the look may drift from macOS's between versions (colors and sizes are close copies, symbols on hover, gray when the window isn't in front), and the green button's long-press tiling menu is missing (option-click still zooms). Moving the real buttons was rejected again for the reason recorded then: AppKit lays them out side by side on every resize.
**Window buttons:** three across don't fit 48 pt. The Search browser stacks them vertically; Wisp doesn't move the system's buttons (macOS lays them out again on resize and full screen, see the title bar entry), so on the left the strip counts as having no room for them and they come back on the existing corner pill (`WindowControlsPeek`), with the strip's top left free for it.
**Rejected:** a narrower full sidebar (titles truncated to nothing, the address pill unusable); folders as their own icons (needs a popover to open them; flattened for now).

## 2026-12-08 — Local builds are re-signed with the Mac's Apple Development certificate (Claude)
- **What:** `scripts/build.sh` re-signs the built app (libraries, `WebAppRunner.app`, then Wisp, keeping each one's
  entitlements) with the first "Apple Development" identity in the keychain (sorted by hash), or `WISP_SIGN_IDENTITY`
  (`-` keeps ad hoc). Xcode still signs ad hoc; `project.yml` is unchanged.
- **Why:** an ad-hoc build's designated requirement is its cdhash, which changes with every build. The legacy login
  Keychain's item ACLs ("Wisp Typed Text", "Wisp Passwords") trust that requirement, so every rebuild asked for the
  login password again, and "Always Allow" never stuck. `TypedTextVault`'s `LAContext.interactionNotAllowed` doesn't
  stop these prompts: it only applies to the data protection keychain. A certificate signature's requirement
  (identifier + Apple anchor + leaf CN) stays the same across builds, so one "Always Allow" lasts. TCC grants
  (camera, Apple Events to Spotify) are tied to it too.
- **Rejected:** `CODE_SIGN_IDENTITY` on the xcodebuild command line (Xcode then wants a development team for the
  package resource bundles); a team or identity in `project.yml` (personal data in a shared file); the data
  protection keychain (needs a keychain-access-groups entitlement and a provisioning profile); an "any app" ACL on the
  items (lets every app read the keys without asking).

## 2026-12-08 — Without the passkey entitlement, tell sites passkeys aren't there (Claude)
- **What:** passkeys in WebKit need Apple's `com.apple.developer.web-browser.public-key-credential` entitlement, which
  Apple grants on request and which needs a provisioning profile. Without it, `navigator.credentials.create/get` fail
  with `NotAllowedError` and `isUserVerifyingPlatformAuthenticatorAvailable()` is false, but
  `PublicKeyCredential.getClientCapabilities()` still says passkeys, hybrid (phone) and passkey autofill all work
  (measured on this Mac, 2026-12-08), so sites lead with a passkey button that fails. `WebEngine/PasskeyFallbackScript`
  sets those capabilities to false in the page's world, every frame, at document start. `Shell/PasskeySupport` reads
  the entitlement from the app's own signature (`SecTaskCopyValueForEntitlement`) and Shell installs the script only
  when it's missing, so a build with the entitlement gets real passkeys with no code change.
- **Rejected:** doing WebAuthn ourselves through `ASAuthorization` (needs the same entitlement for other sites);
  making `navigator.credentials` throw early (WebKit already refuses; faking it more would hide real changes); an
  in-app notice when a site asks for a passkey (more UI for a gap that should close once Apple answers).

## 2026-12-08 — Password suggestions narrow as you type (Claude)
- **What:** the autofill script reports each real (trusted) `input` in a username field as a new focus with the
  typed text; the app filters with `LoginSite.logins(_:matching:)` (start of the username, then a word in it, then
  anywhere; case and accents ignored) and shows or hides the menu. Typing a password or code closes it. Return only
  goes to the menu after the arrow keys picked a row; otherwise it sends the form. The down arrow reopens it.
- **Why:** before, any typed key closed the menu for good, and Return with the menu open was swallowed.
- **Rejected:** prefix-only matching (misses `work.anna@…` for "anna"); filtering in the page script (it never sees
  saved logins, by design).

## 2026-12-08 — The DMG window is drawn by code and laid out by Finder (Claude)
- **What:** `Tools/make-dmg-background.swift` draws the install window's background: night like the icon, faint
  `WispStreamlines`, and a gust from Wisp to Applications rendered like the icon's (faint fibers, blurred, glowed)
  that ends in the brand curl with a thinner trail, like `WispGlyph`. Wordmark in SF Pro Expanded, hint and version in
  SF Pro Rounded. `scripts/make-dmg.sh` makes a read-write DMG, has Finder (AppleScript) set the window, icon size
  112, positions and background, waits for `.DS_Store`, and compresses it. The disk gets Wisp's icon (`.VolumeIcon.icns`).
- **Name plates:** Finder draws item names black in Light Mode and white in Dark Mode over any background, and they
  can't be hidden or recolored. A dark sky would lose the black names, and a light one the white names. A #777 plate
  under each name has about 4.5:1 contrast with both.
- **Its own Finder window:** `make new Finder window` and `set target`, not `open`. With "prefer tabs" on, `open`
  made the disk a tab of another window, which saved that window's size and silently dropped the background.
- **Rejected:** a checked-in PNG (goes stale with the version, and a repo image for one window); a light background
  (the icon is a white breeze on black); writing `.DS_Store` by hand or the `dmgbuild` Python tool (a new dependency,
  against the allow-list); a dark background without plates (black names vanish in Light Mode).

## 2026-12-08 — Releases are signed by a script after an ad-hoc build, and notarized twice (Claude)
- **What:** `scripts/release.sh` builds Release ad hoc as usual (`project.yml` keeps `CODE_SIGN_IDENTITY: "-"`), copies
  the app to `build/release`, then re-signs it with `codesign` inside out: loose libraries, the embedded
  `WebAppRunner.app` (with its own entitlements), then Wisp. Hardened runtime and secure timestamp on all. The app is
  zipped, notarized and stapled, then packed into a DMG that's signed, notarized and stapled too.
- **Why:** the runner is embedded with `codeSign: false`, so Xcode never signs it with the real identity, and local
  builds keep working with no certificate at all. Signing in one script keeps the identity out of `project.yml` (which
  is shared and has no personal data). Notarizing the app on its own first means the copy dragged out of the DMG has
  its own stapled ticket and opens offline; notarizing the DMG makes the DMG itself open without a warning.
- **Entitlements:** the hardened runtime turns down camera, microphone and location requests unless the app asks for
  `com.apple.security.device.camera`, `device.audio-input` and `personal-information.location`. Wisp had only Apple
  Events and Calendars, so a signed build would have quietly refused video calls and maps. The runner gets the same
  three, for when it's signed with the runtime (its ad-hoc copies on the user's Mac are re-signed without it).
- **Rejected:** Xcode archive + `exportArchive` with an ExportOptions.plist (needs the team ID in the repo and still
  doesn't sign the `codeSign: false` helper); `codesign --deep` (Apple advises against it; it applies one
  entitlements file to everything); notarizing only the DMG (the app copied out of it would need the network the first
  time it opens).

## 2026-12-08 — Follow `!#include` in filter lists, and store each scriptlet once (Claude)
- **Why:** uBO's `filters.txt` is a short main file that pulls in its yearly files, general, link shorteners and a
  mobile file with `!#include` (`privacy.txt` pulls in `resource-abuse.txt`). We skipped those lines, so Strict had
  about a quarter of uBO filters.
- **What:** `BrowserCore/Shields/FilterListIncludes` finds the includes that are on for Wisp (it follows `!#if`, so
  `filters-mobile.txt` isn't fetched) and allows only plain `.txt` names next to the list, like uBO, so a list can't
  make Wisp fetch from anywhere else. Each include is a list of its own (`FilterListSource.included(_:)`, id
  `<list>+<name>`, same trust and site limits) with its own conditional download; `ShieldsFiles.expandedText(for:)`
  puts them in place of their `!#include` lines at compile time, so `!#if` blocks still apply. One level only (uBO's
  included files include nothing). Standard's YouTube-only slice doesn't fetch them (none of its rules are in them).
  **Only uBO's own lists have includes followed** (`FilterListSource.followsIncludes`: trusted and not site-limited).
  EasyList Cookie includes `easylist_cookie_specific_uBO.txt`, about 2,000 rules that set consent cookies, many to
  "accepted", and Wisp only ever rejects ("Cookie pop-ups"). Found on the first real rebuild; converter version 8
  rebuilds anyone who got it.
- **Cost:** Strict, today's lists: 163k → 201k rules, 7.5k → 35.6k site scriptlets, helper build 13.4 → 14.1 s,
  compiled lists 60 → 71 MB on disk, ~3 MB more to download every 4 days.
- **The scriptlet index stores each filter once** (`ScriptletIndex.entries`, sites hold `Int32` positions). Many
  uBO filters name hundreds of sites, and a copy per site would have made Strict's index 9.0 MB of live memory in
  the app; it's 3.5 MB this way (0.8 MB before the includes). The saved file changed shape, so an old one doesn't
  load until the helper rebuilds (the version bump makes it rebuild on first launch).
- **Rejected:** saving lists with their includes already merged in (a 304 for the main file would then never
  refresh the yearly files); following includes from any URL (uBO doesn't either).

## 2026-12-07 — YouTube ads: uBO's YouTube scriptlets, trusted ones from uBO's lists only (Claude)
- **Why YouTube ads got through:** they come from the same servers and in the same JSON as the video
  (`adPlacements`, `adSlots`, `playerAds`), so content-rule-list blocking can't touch them; only scriptlets that edit
  that data can. Standard had no uBO lists. Strict had them, but we skipped the fetch/XHR and `trusted-*` scriptlets
  YouTube's rules use, and didn't load `quick-fixes.txt`, where uBO puts YouTube's current fixes.
- **What:** 8 more scriptlets in `WebEngine/ShieldsResponseScriptlets.swift`, our own code like the rest (uBO's are
  GPLv3): `json-prune-fetch-response`, `json-prune-xhr-response`, `json-edit-fetch-response` (removal only),
  `trusted-replace-fetch-response` (`trusted-rpfr`), `trusted-replace-xhr-response`, `trusted-replace-node-text`
  (`rpnt`, `trusted-rpnt`), `trusted-edit-inbound-object`, `trusted-prevent-dom-bypass`. json-edit queries are a
  small subset of uBO's syntax: `.a`, `..a`, `*`, `[?…]` filters (`==`, `!=`, `*=`, `^=`, `$=`, `=/re/`, `!`), and
  remove, `=json`, `=repl({regex, replacement})` or `+={…}`.
- **Trust:** `trusted-*` scriptlets rewrite page code and what the page sends, so, like uBO, they're only taken from
  trusted lists (`FilterListSource.isTrusted`, true only for uBO's own lists). Exceptions for them come from any list.
- **Standard gets YouTube only:** `FilterListSource.onlySites` keeps just a list's scriptlets for youtube.com,
  youtube-nocookie.com and youtubekids.com (`limited(to:)`), so Standard takes uBO filters and Quick fixes for YouTube
  without uBO's broader rules elsewhere. Strict takes both whole. Same id, so one download serves both. Converter
  version 6, so existing lists rebuild.
- **Fixed on the way:** `onChain` (set-constant, abort-on-property-*) let a second chain through the same missing
  parent replace the first one's trap, so of uBO's three `ytInitialPlayerResponse.*` rules only the last worked; traps
  now pass through to earlier ones. `json-prune`'s `[-]` removes the whole array item, like uBO (it removed only the
  leaf). `rpnt` checks a script again while WebKit is still adding its text in pieces (text and characterData records
  until DOMContentLoaded); otherwise YouTube's long inline scripts were seen half-written and never changed.
- **Checked:** a web test per scriptlet, and a page streamed in two pieces for the split script (fails without the
  fix). A temporary probe on live youtube.com with Wisp's profile and Standard's YouTube rules: Shields off, the player
  data had `adPlacements`/`adSlots` and ad-unit stats were sent; on, the first video had none, and after moving to
  the next video no ad-unit stats were sent (`get_watch` still carries `adPlacements`: uBO only renames `adSlots`
  there, which is enough). In the app, two videos played with no ad.
- **Rejected:** uBO's scriptlet sources (GPLv3); `trusted-*` from any list (any list could then rewrite pages);
  all of uBO's lists on Standard (Standard should rarely break a site).
- **Known gap:** `!#include` lines in uBO's `filters.txt` (its yearly files) aren't followed, so Strict misses most of
  uBO filters' rules. YouTube's are in the main file.

## 2026-12-07 — Mod sounds play through a running audio engine (Claude)
**What:** `ModSoundPlayer` (browser and keyboard sounds) now keeps every sound for its voice as an `AVAudioPCMBuffer`
(made off the main thread when the mod turns on) and plays them on four `AVAudioPlayerNode`s of an `AVAudioEngine`,
taking turns so fast typing overlaps. Each play is stop → schedule → play on the next node. The output's buffer is
asked down to 256 frames (`kAudioDevicePropertyBufferFrameSize`, a public CoreAudio property). The engine runs only
while a sound mod is on and Wisp is in front (`ModsController` sets `isActive` from app activation) and stops when the
mod goes off. If it can't start (no output), sounds fall back to `NSSound`. Ambience stays on `NSSound` (a loop, so
delay doesn't matter).
**Why:** the user heard a lag between typing and the click. `NSSound.play()` sets up its own audio path each time
(tens of milliseconds, more when the audio hardware has gone quiet), and each sound was synthesized on its first
press. Now a key press only hands a ready buffer to a running engine.
**Gotcha:** `scheduleBuffer(_:at: nil)` on a node that has been "playing" with nothing queued puts the buffer at the
start of the node's timeline, which is already past, so it's never heard (reproduced in offline rendering). Stopping
the node first restarts its clock; that's why each play is stop → schedule → play.
**Cost:** a running engine renders silence while Wisp is in front with a sound mod on (a little CPU and keeps the
audio device awake); nothing when the mod is off or Wisp is in the background. Two engines when both browser and
keyboard sounds are on; sharing one is a possible follow-up.
**Rejected:** keeping `NSSound` and pre-warming it (still pays the per-play setup); `AudioServicesPlaySystemSound`
(needs files on disk, its own delay, no volume control); one engine always running (costs power when unused).

## 2026-12-07 — The hover sidebar only slides, and stays built between reveals (Claude)
**Asked:** the sidebar that slides in on hover lagged and showed a flash of itself "like an artifact" as it went away; make it really smooth.
**What:** `SidebarPeek` no longer inserts and removes the card with a `.move` + `.opacity` transition. The card is built once (off-screen, one frame before its first slide), then moved with `.offset` only; when it has fully slid out (`withMotion(_:_:completion:)`, new in DesignSystem `Motion.swift`, `.removed` criteria) it's drawn at zero opacity, and it's let go after 30 s unused. `PointerPresence` sits at the card's resting place (added after the offset), only while shown, so it doesn't report "outside" while the card is still sliding under a pointer at the edge. Hide delay 350 → 200 ms.
**Why:** Liquid Glass (`glassEffect`) doesn't fade with `.opacity`: in a removal transition the glass lingers for a frame after its content, the flash the user saw. Building the whole `SidebarView` on every hover ate the slide's first frames (the lag). Sliding a built card is just moving a layer.
**Cost:** a parked card is a second `SidebarView` that still updates with the model (titles, loading) for up to 30 s after the last reveal; nothing after that, and nothing for people who never hover the edge.
**Rejected:** keeping the card mounted forever (it would keep updating the whole time the sidebar is hidden); an opacity fade with a `GlassEffectContainer` (still a fade of glass); dropping glass for the peek (it should match the rest of Wisp).

## 2026-12-07 — The command bar shows what Return will do (Claude)
**Asked:** the ⌘T bar looked generic; make it more interesting.
**What:** `CommandBarPanel` keeps its size and spot (so the start page's pill still "comes alive" into it) and gains:
the leading glyph mirrors the selected row (`SuggestionIcon`, keyed by `SuggestionIcon.key(for:)` so it only pops when
the picture changes, not per letter); an ink chip for the mode (`CommandBarLead` in BrowserCore: tools, a known bang,
or "?" ask, only when that feature is on); a rotating placeholder (`CommandBarPrompts`, starting from the first line
each time the bar opens, only naming what's on); a light gust across the rim on open and on mode change
(`CommandBarRim`, a `Canvas` that only exists for ~1 s); one `WispLiquidSilver` highlight that glides between rows
(placed from row anchors, so it keeps its state and pointer pool instead of being rebuilt per row); a Return keycap on
the lit row; neutral icon tiles; a divider that fades at both ends. New parts are in `Shell/Views/CommandBarParts.swift`.
**Why this shape:** it stays ink on neutral (the user dislikes colorful tiles), reuses the brand's wind and silver, and
every new piece says something (what Return does, which mode you're in, what you can type) rather than decorating.
**Explicit ink, not `.primary`:** inside Liquid Glass, semantic styles adapt to what's behind them; on the silver row in
dark mode the title turned black. Rows, glyph, keycap and divider use `WispPalette.ink` with opacity.
**Motion:** the placeholder, rim gust and glyph pop stop with motion off or Reduce Motion (static placeholder: "Search,
enter an address, or type / for tools"). VoiceOver reads that line too (`CommandTextField.accessibilityLabel`), since
the visible placeholder is SwiftUI text, not the field's.
**Shape: like Spotlight (asked next, then changed by the user):** the field is a glass `Capsule` and the rows are a
separate glass card (24 pt corners) floating 8 pt below it, like Spotlight on macOS 26. The lit row's corners are the
card's minus its 8 pt inset, so the curves run parallel; the mode chip is a capsule. The start page's `StartSearchPill`
uses `CommandBarPanel.fieldShape`, so opening search is the same capsule coming alive. The rim gust runs on the capsule
only. New `wispSurface(in:)` (`WispShapedSurface`) gives any shape the glass/material/solid looks. Tried first and
dropped at the user's request: a single surface that turned from a capsule into a "leaf" (big corners top left and
bottom right, small ones on the other diagonal). Off-screen renders show short stray lines at a capsule's ends whenever
it's outlined; a plain SwiftUI `Capsule().strokeBorder` shows the same, so it's the renderer, not the bar.
**Just the bar until you type (asked next):** an empty new-tab bar has no rows anywhere (`buildCommandSuggestions`
returns [] for empty `.newTab` text; before, only the start page did, and the floating bar listed other windows' tabs).
While empty it glows (`CommandBarIdle`, `CommandBarGlow`), built like Apple's glow: the capsule stroked four times
with an angular gradient, crisp to soft (1.2 pt edge; 4 pt blurred 3.5; 9 pt blurred 12; a 16 pt bloom blurred 28). Each
of the gradient's 8 stops brightens and dims on its own slow rhythm, the ring turns a lap every 40 s and the whole glow
breathes every 5 s, so it shimmers in place rather than running. It's SwiftUI shapes with `.blur`, not a `Canvas`: the
first glow was a canvas 20 pt bigger than the bar, and its blur was cut off at the canvas's edges (seen by the user in
the app). **Colors (the user's choice):** the new Apple Intelligence look (iOS 27 Siri; WWDC 2026 art, the Swift bird in white
light with gold and blue where it catches): gold #F5B556, warm light #FFE8C2, white, ice blue #9EB8FF, blue #4D6BFF, pale
blue #CCD9FF, white, light gold #FFDB9E, so gold and blue face each other around the ring. In dark mode the edge and the
light hugging it are mixed toward white (a hot white core with color in the bloom); in light mode they keep their color,
since white doesn't show on a white page. Apple gives no official values; these were picked by eye from the art. The
user chose color over white light, then asked for these over the older purple/pink/orange glow (#BC82F3 etc., an
open-source copy of iOS 18's). It's the one place Wisp's chrome uses color. The angular gradient is swept around a square and stretched to the bar
(`scaleEffect`), because swept around the 600×56 bar directly the colors bunched up mid-edge, where the angle changes
fastest; each layer is the colors masked by a stroke of the capsule, painted 24 pt past the bar so the wide strokes have
color to show. It runs
only while the bar is empty, its window is key (`controlActiveState`), and for 30 s after it opened, emptied or the
pointer came over it, then fades out and stops drawing; ≤30 fps. Tried and changed at the user's request: two light
streaks circling the rim ("more of a glow and not a running thing"), then a single canvas halo (cut off).
**Checking it off-screen:** `NSView.cacheDisplay` skips SwiftUI's `.blur` (layers come out as hard bands); render
`CommandBarGlow` with `ImageRenderer` instead. The rim gust no longer plays on open (the glow does that job), only on mode change.
When the card drops in, its rows slide in one after another (`CommandBarRows`, 28 ms apart, through `motion.animation`).
Rejected: faint wind lines drifting through the field (in renders they read as scratches); animating forever (an idle
new tab would keep redrawing).
**Rejected:** clickable "/ ! ?" key hints in the empty bar (said the same as the rotating placeholder, twice the chrome);
a bang favicon in the chip (dark favicons vanish on ink, and the glyph already shows it); a rim gust on every keystroke
(busy); color accents per mode; Spotlight's blue selection (Wisp's accent is ink, and the silver row is Wisp's own).
**Ask in the bar, and the glow is its (asked next):** "you can also ask the assistant in the bar", with the glow and
asking only there when the user turned it on in setup or the Mods store. New opt-in `BrowserFeature.askBar` ("Ask in
the bar", `isOptIn` like the Assistant, `needsAssistant`, so its requirement is the Assistant): listed in
`ModToolGroup.productivity` right after the Assistant, so it's in the Mods store and setup's folded tool list (hidden there
before macOS 26, like the Assistant), and in Settings ▸ Features under the Assistant switch. Turning it on in setup or
Settings also turns on the Assistant (`FeatureToggle` now turns on `requirements`, as the store already did). It's
separate from the existing "Questions in the command bar" mode (which sends "?" questions to the side panel) because it
changes the bar everyone sees, and the user asked for an explicit switch. While it's on (with the Assistant on and the
model available, `BrowserWindowModel.asksInBar`): the bar glows (`CommandBarIdle` is only built then), the placeholder
says "Search or ask anything", an Ask row is always offered after the others for plain text (`AskBarRows` in
BrowserCore, tested; never for addresses, "/" tools or empty text), and choosing it keeps the bar open: the answer
streams into a glass card under the field (`CommandBarAnswerCard`, `AnswerView`, scrolls past 320 pt), the field empties
and says "Ask a follow-up", and the next Ask row comes first and continues the same chat (`askInBar`: a new chat only for
the first question; a follow-up before the answer finished stops it). "Open in Assistant" moves the chat to the side
panel. The glow stays lit while it answers, typing or not (`isThinking`). Requests to do something ("close my YouTube
tabs") still plan in the assistant panel, as before. **Rejected:** making plain words ask by default (Return on words
still searches; asking is one arrow key away, and first while following up); showing the answer and the rows together
(too tall over a page; typing a follow-up swaps the answer for rows, emptying the field brings it back).

## 2026-12-07 — Setup picks tools by pack; new people start small (Claude)
**What:** setup's Page tools and Power tools steps are one step, `OnboardingStep.tools` ("Pick your tools",
`ToolsStep`): cards for Just browsing, Student, Work, and Music & games (`BrowserCore/Mods/ModPacks.swift`, `ModPack`),
with every tool's switch folded under "Choose tools one by one". The first time a new person reaches the step,
`startWithEverydayTools()` leaves only the Everyday tools on, then the pack matching the Spaces they picked in Places
is chosen (Study → Student, Dev → Work). A pack is "picked" while everything in it is installed; unpicking removes what
no other picked pack has, never the Everyday tools. Packs list their requirements (Student and Work include the
Assistant), so unpicking cleans up after itself.
**Why:** the direction is a small browser people make theirs. A pack is one decision about who you are instead of
nineteen switches to understand. Setup opened again from Settings (`isRerun`) and people who skipped setup keep every
tool, so no existing browser loses anything.
**Trade-offs:** `disabledFeatures` still stores "off", so a feature added in a later version starts on even for people
who started small; revisit if that brings back clutter. The Student card mentions Apple's assistant, which isn't on
macOS 15; the quiz tools then say what they need.
**Rejected:** a pack step on top of the old two steps (setup was already 18 steps); single choice (people are
students and gamers); changing the default for everyone, including existing users (they'd lose tools they use).

## 2026-12-07 — Wisp's features as tools in the Mods store (Claude)
**What:** the store lists every feature except the core ones as a tool mod (`Mod.Effect.tool(BrowserFeature)`,
`ModKind.tool`, `ModCatalog.tools`), in four groups (`ModToolGroup`: Everyday, Productivity, Study, Music & privacy).
Installing a tool is `BrowserSettings.setEnabled(feature, true)` plus its requirements (Quiz me and Explain simply
need the Assistant); uninstalling switches it off and keeps its data. OPEN on an installed tool goes to the Settings
pane that has it (`BrowserFeature.settingsPane`, tested against `SettingsCatalog`). Core, never in the store:
audio and picture in picture, Passwords, Mods (and everything that isn't a `BrowserFeature`: tabs, Spaces, Shields,
history, downloads).
**Why:** the plan is a small browser people build up from the store, so Wisp can suit students, gamers and people
who just want a clean browser. Features are already built in and lazy, so a real plug-in system would only add
risk (a signed Mac app can't safely load downloaded code); the store is a new front door on the same switch, so
Settings ▸ Features, setup and the store can't disagree. Tools stay out of `ModSettings` and the Mods menu (they have
their own menus); `ModCatalog.looks` / `look(id:)` keep the menu's mods apart.
**Not yet:** new people still start with every tool on (the old default); the next steps are a setup question that
installs a pack per audience, then a smaller starter set for new installs only, keeping existing setups as they are.
Small helpers in `ConvenienceSettings`, the panic button and Clean your soul aren't tools yet.
**Rejected:** separate "installed" state for tools in `ModSettings` (two switches for one thing would drift); ON/OFF
pills for tools (OPEN, like the App Store, says it's an app-sized thing with its own place); dependents being
uninstalled along with what they need (surprising; their page says what's missing instead).

## 2026-12-07 — More mods: 43, still all made on the Mac (Claude)
**What:** 23 more mods (7 page styles, 6 filters, 3 browser and 3 keyboard sound packs, 4 ambience loops) and four
more collections. New voices in `ModSynth`: `wood` (marimba: the note plus overtones at 3.93× and 10.7×), `pluck`
(Karplus–Strong string), `scifi` (sine sweeps with vibrato) and `mechanical` (a click down, a softer click up 45 ms
later). New loops: fireplace (brown rumble plus high-passed crackles and pops), wind (noise through a one-pole filter
that opens with gusts whose periods divide the loop), crickets (two out-of-step crickets, three 22 ms pulses per chirp
at 4.2 and 4.65 kHz), stream (pink noise, hiss and rising bubbles).
**Why:** a store with a few items per shelf looked empty; every new sound is still a few lines of math, so the
download doesn't grow and nothing runs until a mod is on. Site styles stick to stable hooks (YouTube's element names,
X's `data-testid`, GitHub's container classes) and fail safe: if a site renames them, the mod does nothing.
**Rejected:** recorded samples (megabytes per pack); a generic "dark mode" filter replacing Wisp's Dark pages (Quick
dark is a filter trick for a look, Dark pages stays the real feature); mods that hide ads or trackers (that's Shields).

## 2026-12-07 — The Mods store follows the Mac App Store's layout (Claude)
- **Asked:** "like a real app store with a grid layout like the real app store".
- **What:** `ModStoreView` is a sidebar (search, Discover, the five kinds as categories, Installed with a count) and a
  scrolling page: Discover (`ModHeroBanner` for today's mod, `ModCollectionBanner`s from `BrowserCore` `ModCollection`,
  a `ModShelfHeader` + `ModRowGrid` per kind with See All), category and collection pages (`ModGridPage`), search
  results, Installed (the same grid with Uninstall links, then volumes) and a product page per mod
  (`ModProductPage`: back, 128 pt tile, GET, an info strip, a preview, About, "More …"). Rows are the App Store's:
  hairline, tile, name (two lines), a short subtitle (`Mod.storeSubtitle`), GET → spinner → ON/OFF pill. The detail
  sheet from the first version is gone; pages replace it, as in the App Store.
- **Previews are real:** filters show before/after with SwiftUI's nearest match to the CSS; sounds show the actual
  `ModSynth` samples as a waveform (`ModSynth.sample(for:)`, `peaks(_:count:)`, made off the main thread).
- **Checked without opening Wisp:** rendered the pages off-screen (a temporary test target with `NSHostingView` in
  a borderless window at −4000, light, dark and narrow; removed afterwards). Fixed from that: truncated row titles,
  collection banners that broke when narrow (now stacked cards, one column when narrow), the filter preview's text
  running off its edge, a dotted waveform baseline. `cacheDisplay` doesn't capture SwiftUI color effects
  (grayscale etc.); `ImageRenderer` showed the five filter tiles do differ.

## 2026-12-07 — A Mods store with install and uninstall (Claude)
- **Asked:** make the mods menu like an app store where you install and uninstall things.
- **What:** `AppPage.mods` (`Shell/Mods/ModStoreView.swift`, `ModStoreParts.swift`): Discover (today's mod from
  `ModCatalog.featured(on:)`, then a grid per kind, search with `ModCatalog.search`), Installed (switches, Uninstall,
  volumes), a detail sheet (works on, honest size, "Free, built in", what a one-at-a-time mod would replace), Get with
  a short spinner, Listen (`ModPreviewPlayer`: three cues, a burst of typing, or five seconds of ambience).
- **Installed and on are separate** (`ModSettings.installedIDs`/`enabledIDs`): Get installs and turns on; turning
  off keeps it installed; Uninstall removes both. Files from before the store count enabled mods as installed.
- **The Mods menu lists only installed mods**, rebuilt on open (`ModsMenu` is the menu's delegate), with Browse
  Mods… at the top. Why: the menu stays short; the store is where you look around.
- **Nothing is downloaded:** "installing" is a state change. The 0.55 s spinner is there so Get feels like getting
  something; the detail card says plainly that it's built in. Rejected: a real remote catalog (needs hosting, review
  and signing for CSS that runs on every page, and breaks "lightweight first").
- **Look:** ink symbols on neutral tiles like the rest of Wisp. Filters' tiles show a muted mini page with SwiftUI's
  nearest match to the filter, since color is what a filter changes. Rejected: colorful gradient tiles (the user finds
  them tacky).

## 2026-12-07 — Built-in mods (Claude)
- **Asked:** built-in mods like Opera GX's, in a menu, without opening Opera GX.
- **What:** a fixed catalog of 20 mods (`BrowserCore/Mods/ModCatalog.swift`) in five kinds: page styles (mixable),
  filters, browser sounds, keyboard sounds and ambience (one at a time each). `BrowserSettings.mods` keeps the ids
  that are on and two volumes. Picked from a top-level Mods menu (`Shell/Mods/ModsMenu.swift`, ticks in
  `AppController.validateMenuItem`), Settings ▸ Power tools (`ModsSettingsSection`) or "/" ▸ mods. Feature switch
  `BrowserFeature.mods` hides the menu and undoes everything.
- **Page styles and filters are CSS only**, one feature script (`Features/Mods/ModScript.swift`, own content world,
  main frame, document start) carrying every sheet keyed by site; open pages update without a reload. Filters go on
  `html`, the one element whose `filter` doesn't turn into the containing block for fixed headers. Rejected: a
  WebGL "shader" overlay like GX's (a GPU layer over every page, and it can't see cross-origin pixels anyway).
- **Sounds are synthesized, not recorded** (`ModSynth`: decaying sines, square waves, bell partials, noise bursts;
  seeded randomness; 16-bit WAV in memory). Zero bytes added to the download; a sound pack costs a few hundred KB
  of `NSSound`s only while it's on, made on first use of each sound. Ambience is a 12 s loop (about 0.5 MB) made off
  the main thread, with its last second blended into its start so it repeats without a seam. Rejected: bundled
  sound files (megabytes for an opt-in toy), AVAudioEngine (an audio graph running for a click; `NSSound` plays
  short in-memory WAVs with nothing to keep alive).
- **Nothing exists until a mod is on:** `AppController.observeMods` makes `ModsController` only when the feature is
  on and a mod is picked, and drops it after undoing everything. The keyboard monitor exists only while a keyboard
  sound is on; it skips held keys and ⌘/⌃ shortcuts. Ambience plays only while Wisp is the active app (like GX's
  background music), following `NSApplication` activation notifications.
- **No themes or wallpapers:** Space colors and Places already theme Wisp, and the minimal-chrome rule (ink on
  neutral) argues against GX-style color packs for the browser's own UI.

## 2026-12-07 — Proton VPN in Wisp (Claude)
- **Asked:** an integrated VPN that activates Proton VPN.
- **How it works:** Proton VPN has no public API, SDK or browser proxy for other apps. Its Mac app (6.5.2 checked)
  registers `protonvpn://`, but its URL handler only accepts `protonvpn://refresh` (read in Proton's open-source
  `apps/macos/ProtonVPN/AppDelegate.swift`); there's no AppleScript dictionary or connect intent either. What it does
  have is a normal macOS VPN profile (System Settings ▸ VPN; `scutil --nc list` shows `[VPN:ch.protonvpn.mac]`,
  WireGuard system extension). So `Shell/VPN/ProtonVPN.swift` finds that profile with public SystemConfiguration
  (`SCNetworkServiceCopyAll`, interface type "VPN", subtype = the app's bundle ID), follows its status with an
  `SCNetworkConnection` callback on the main queue, and turns it on and off with `SCNetworkConnectionStart`/`Stop`.
  Pure parts (status mapping, picking the profile, wording, settings, the stop watch) are in `BrowserCore/VPN/` with
  `VPNTests`. No private API, no new entitlement (Wisp isn't sandboxed), no dependency.
- **Whole Mac, not per-browser:** the profile is the system VPN, so it covers every app. Said in the quick settings
  row ("On · covers your whole Mac") and the Settings footer. Wisp never turns it off by itself (not on quit, not when
  a private window closes), because other apps rely on it.
- **"Keeps itself on":** Proton saves its profile with on-demand rules (Connect, always) and it has a kill switch,
  so a stop from outside its app may reconnect at once. Wisp can't change another app's on-demand setting with public
  API. `VPNStopWatch` notices a reconnect within 8 s of asking to stop; Wisp then says so and opens Proton VPN, whose
  Disconnect turns on-demand off. Not yet seen live (the user chose to test switching themselves).
- **Not set up:** without the app, the row offers "Get Proton VPN…" (protonvpn.com/download in a tab); with the app
  but no profile (never signed in or connected), "Open Proton VPN". Wisp looks again whenever it comes to the front.
- **Where it shows:** quick settings (the "…"/gear) row with a switch; Settings ▸ Privacy ▸ VPN (feature switch, VPN
  switch, Open Proton VPN, "Turn on when Wisp opens", "Turn on when I open a private window", the badge); "/" ▸ vpn
  toggles it; a small ink "VPN" tag at the start of the sidebar's address pill while it's on (none in the compact
  bar). Country and server choice stay in Proton's app: Wisp doesn't touch the profile's settings.
- **Cost:** `BrowserFeature.vpn` (on by default, kept out of `powerTools` since its section is in Privacy). Like the
  mini player, `ProtonVPN` is made while the feature is on: one Launch Services lookup, one read of the network
  settings and one status callback; nothing polls. Without Proton VPN installed it holds nothing.
- **Rejected:** a WireGuard tunnel inside Wisp from a Proton config file (needs a Network Extension, an Apple
  developer entitlement and the user's keys, and would still be system-wide); Proton's browser-extension proxies
  (private, account-bound API); driving Proton's window with accessibility (fragile, needs a permission); shelling
  out to `scutil --nc start` (same API with a process per click).

## 2026-12-07 — Proton VPN, round two: a colored shield, native install, a connection card (Claude)
- **Asked:** the VPN fully inside Wisp (switch it without going to Proton's app), green when on and red when off,
  nothing in the address bar (the VPN tag and the extensions made it cluttered), an animation telling you where you
  connected, and installing Proton VPN automatically after setup (if ticked) or when it's got from the Mods store.
- **Where it shows now:** a shield in the sidebar's bottom row (and after Shields in the compact bar), green
  (`checkmark.shield.fill`) on, red (`shield.slash.fill`) off, amber and pulsing while it changes. This overrides the
  "ink on neutral" rule for this one icon because the user asked for green/red. Its panel has the switch, where you're
  connected, "Choose a country…" (opens Proton's app, the only place a server can be picked) and VPN settings. The
  "VPN" tag in the address pill is gone, and so is `VPNSettings.showsBadge` (the decoder ignores the old key).
- **Extensions off the pill too:** `ExtensionsToolbar` moved to the sidebar's bottom row (two pinned, then the
  puzzle menu, popovers open above). The pill keeps only translate, reader and Shields.
- **Switching is native:** `SCNetworkConnectionStart`/`Stop` on Proton's profile, as before. Seen live: on from Wisp,
  then off, and it stayed off (Proton's profile had no on-demand rule). If it ever reconnects by itself, Wisp now only
  says so (no longer opens Proton's app unasked).
- **Where you connected:** Proton's own `/vpn/location` answers 422 through its tunnel, and `/vpn/logicals` needs
  Proton's app headers and a session, which Wisp shouldn't fake. So, only while connected, Wisp asks ipinfo.io (city,
  country, network) with Cloudflare's `cdn-cgi/trace` as a fallback, on an ephemeral session with no cookies. Those
  requests go out through the VPN, so they see the VPN's address, never the real one. Nothing is asked while it's off.
- **Connection card:** `VPNConnectionCard` slides from the top of the key window only ("Connecting to Proton VPN…",
  then "Connected · flag place" with address and network, or "VPN is off"), with `VPNPulse` rings that respect the
  motion setting. Shown 7 s, setting "Show where I connected" (on).
- **Native install:** `ProtonVPNInstaller` reads Proton's own Sparkle feed (the one Proton's app updates from), picks
  the newest stable release for this macOS, downloads it to a temporary folder and only opens it if the size, SHA-256
  and Proton's Ed25519 signature (the `SUPublicEDKey` in Proton's app) all match. It then mounts it read-only, checks
  the app's code signature against Apple-anchored, `ch.protonvpn.mac`, team J6S6Q257EK with nested code, and copies it
  with `ditto` to /Applications (or ~/Applications), never over an existing copy. The temporary folder is always
  deleted. Gatekeeper still checks it on first open; Wisp then opens Proton's app once so the person can sign in
  (Proton's login can't be done from outside its app). Checked against the real 6.5.2 download: every check passed.
- **When it installs:** the panel's Install button; `finishOnboarding` when the VPN feature is on; and in
  `applyPowerTools` when the feature goes from off to on (the Mods store's Get) while no setup window is open.
- **Rejected:** opening protonvpn.com/download in a tab (what round one did; the user wanted it native); Homebrew
  (not on most Macs, and runs a third-party script); an installer pkg with admin rights (Proton ships a drag-to-install
  dmg, so no root is needed).

## 2026-12-07 — Clean your soul and the panic button (Claude)
- **Asked:** Opera GX's "clean your soul" and panic button, in Wisp's way (without opening Opera GX). The user's own
  shape: a "Clean your soul" setting shared by Clear History and Clean up that refills cleared history with wholesome
  pages; a "Clean your soul" button in History that keeps your history and only gets rid of the pages you pick;
  a panic button that's easy to reach, with an onboarding step asking for its key.
- **Wholesome refill (`BrowserCore/Cleaner/WholesomeHistory.swift`):** the cleared visits' own times are reused, so
  history keeps its shape instead of looking wiped. About 40 fixed pages (Wikipedia, Khan Academy, NASA, Project
  Gutenberg, MIT OpenCourseWare, Britannica…), shuffled so every page shows before any repeats. Capped at 400
  visits so clearing years of history doesn't write years of fake history. No network, no AI, nothing fetched.
  Rejected: generating pages from your interests (needs your history to pick them), and refilling with live search
  results (contacts sites).
- **Picking sites (`SoulSites`):** History's sheet lists your busiest sites, merged by registrable site (m.youtube.com
  counts as youtube.com) with a quiet "time sink" hint for well-known ones; nothing is ticked for you the first time.
  Picks are remembered (`CleanupSettings.soulSites`) so next time is one click. Local hosts (localhost, IPs,
  .local, .test) are left out: they're dev servers, not sites to hide. "Swap in wholesome pages" (on by default)
  can be turned off to just forget the sites.
- **Panic (`BrowserCore/Panic/`, `Shell/Panic/`):** one key covers every normal window with a calm page (Wikipedia by
  default, or Khan Academy, Google Docs, news) in a fake-quiet address capsule, mutes every playing tab, pauses the
  video window, retitles the window, and hides the tabs from accessibility too. Pressing it again brings everything
  back exactly as it was: nothing is closed, reloaded or navigated. Rejected: hiding the app (the Dock and ⌘Tab
  still show Wisp's tab title) and opening a real tab (it would land in history and the sidebar).
- **Key:** ⌃⌘P in every shortcut set ("P for panic"; free in all of them). Opera GX uses F12, so Settings and the
  onboarding step offer "Use F12" in one click. The onboarding step comes right after Shortcuts. Also Window ▸
  Panic Button (retitled End Panic), the quick menu (⚡) and "/" ▸ panic.
- **Not covered:** mini windows and web apps (their own processes). The side apps panel is hidden under the cover
  but not muted (it isn't a tab). Panic is not a privacy feature: the tabs are still there for anyone who presses the key.

## 2026-12-07 — Clean up (Claude)
- **Asked:** a cleaner for cache, cookies and the like, as in Opera, in Wisp's look (without opening Opera to copy it).
- **What:** an in-window page, `AppPage.cleaner` "Clean up" (like Activity Monitor), opened from History ▸ Clean Up…
  (`ShortcutAction.cleanUp`), `WispTool.cleanUp` ("/" ▸ clean, Privacy group) and a "Clean up…" row in Settings ▸
  Privacy. Logic in `BrowserCore/Cleaner/` (`CleanupItem`/`CleanupRange`/`CleanupSettings` in
  `BrowserSettings.cleanup`, `CleanupEstimate`, `CleanupKeepList`, `CleanupSummary`); WebKit in
  `WebEngine/WebsiteDataCleaner.swift`; UI in `Shell/Cleaner/` (`CleanerModel`, `CleanerView`,
  `CleanupSettingsSection`). Also `LibraryDatabase.historyCount(since:)` and `DownloadManager.clearInactive(since:)` /
  `inactiveCount(since:)`.
- **Items:** cache, cookies, site data (every WebKit type that isn't cache or cookies), history (with its page
  words), the downloads list (files stay). First visit picks cache and the downloads list: nothing you'd miss.
  Rejected: open tabs and passwords (Opera GX's cleaner has tabs; closing tabs from a "cleaner" surprises people,
  and passwords deserve their own place).
- **Which data:** the shared data store plus every Space that keeps its own (`AppController.websiteDataStores()`).
  Private windows are memory-only, so there's nothing to clean. Web apps (own processes, own bundle ids) are not
  included.
- **Sizes (private API):** WebKit's public API lists and removes data but can't say how big it is. Safari's settings
  use `-[WKWebsiteDataStore _fetchDataRecordsOfTypes:withOptions:completionHandler:]` with
  `_WKWebsiteDataStoreFetchOptionComputeSizes` and `WKWebsiteDataRecord._dataSize` (`_WKWebsiteDataSize
  sizeOfDataTypes:`). `SizeSPI` checks each selector with `responds(to:)` first; without them the page shows site
  counts and the button just says "Clean". Checked on this Mac: a 200,000-character `localStorage` item measures
  about 49 KB. Rejected: summing WebKit's folders on disk (layout is internal and changes; can't split by type
  or by range). `URLCache.shared` (Wisp's own small fetches) counts as cache.
- **Range:** WebKit clears by date, but records have no dates, so sizes are for everything kept; with a shorter
  range the caption says "At most, from today" and the button drops the size. History and downloads counts follow
  the range.
- **Keep favorites signed in** (default on): by site (`LoginSite.site(forHost:)`), so a favorite on
  mail.example.com keeps .example.com and accounts.example.com. All time: records for kept sites are skipped, then
  any non-kept cookie left over is deleted one by one (in memory-only stores WebKit's remove-by-record sometimes
  leaves cookies; seen in tests). Shorter range: WebKit can only clear by date, so kept sites' cookies are read
  first and put back; their site data from that range goes. Rejected: per-site picking UI (too much for a cleaner).
- **Asks first** only when cookies or site data are picked ("Sign out of sites?"); cache, history and downloads
  clear straight away, since you ticked them on a page made for it.
- **Look:** ink on neutral (DECISIONS "Quiet chrome"): one big number in `wispDisplay` over faint
  `WispStreamlines`, a thin bar of what takes the room (picked pieces in ink, a step lighter per piece, others
  faint), check rows in a `WispCard`, the black-and-white `WispPrimaryButtonStyle` capsule. After a clean the
  number becomes "Freed 210 MB" (`BreezeText`) and the wind lines blow off to the right and fade
  (`withExpressiveMotion`, skipped with motion off or Reduce Motion). Rejected: Opera GX's colored gauges.
- **Shortcut:** ⇧⌘⌫ in every set, as in Chrome, Edge and Opera ("Clear browsing data"). The Chrome set used it for
  Clear History, which now has no default key there; Clean up covers history too.
- **Cost:** nothing until the page opens (the model is made then). Measuring walks each store once per opening.

## 2026-12-07 — A Spotify button in the mini player (Claude)
- **Asked:** a button in the player that opens the full Spotify, like other players' Spotify button.
- **What:** `SpotifyButton` (MiniPlayerParts.swift) calls the existing `SpotifyPlayer.openSpotify()` (the app at the
  song, or the Spotify tab for the web player). Top-right in Aura, after the title in Mini, beside the title in Vinyl.
- **Drawn, not the app icon:** `NSWorkspace.icon(forFile:)` returns whatever picture the user pasted on Spotify.app
  in Finder (on the test Mac, a face), so the button draws Spotify's mark (green disc, three arcs) with a Canvas.
  Rejected: the open.spotify.com favicon (MiniPlayer can't import WebEngine's `FaviconLoader`).
- Kept: clicking the cover still does the same thing.
- **Changed the same day:** the user asked for the web player in a small built-in panel like Opera GX's, not the
  Spotify app. `SpotifyPlayer.openWebPlayer` (set by AppController) toggles Spotify in the frontmost regular window's
  side app panel, loading `NowPlaying.webPlayerURL` (spotify:track:ID → open.spotify.com/track/ID) only if the panel
  isn't loaded yet, so a playing web player never reloads. It reuses side apps instead of a second panel:
  `SideApps.spotify` is a built-in app with a fixed id (docking Spotify keeps that id, so the open page carries over),
  held as `SideAppsHost.extraApp` while it isn't docked; it shows in the bar while open and doesn't need the side apps
  feature. `SideApps.keepsPlaying` keeps Spotify out of the "keep loaded" budget so closing the panel never stops the
  music. Private windows don't get it (the frontmost regular window is used); with no regular window the button falls
  back to the Spotify app. Where it's already playing in Wisp (a tab or the panel), the button still goes there.
  Rejected: a separate Spotify-only panel (duplicate of the side app panel), auto-docking Spotify (changes the
  user's list without asking), the phone layout (Spotify's mobile site pushes the app).
- **Spotify fits its panel (same day):** the user found the web player squished and unusable in the 400 pt panel.
  Measured in an off-screen web view: Spotify's page sets `body { min-width: 800px }` (its player bar 620 px), so at
  400 it was cut off and scrolled sideways. Now Spotify has its own panel width (`SideAppSettings.spotifyPanelWidth`,
  default 640, 560–1000; other apps keep the shared 320–720 one), and its page is zoomed to fit its 800 px layout
  (`SideApps.pageZoom`: width / 800, never below 0.7, so 80% by default; `SideAppsHost.fitToPanel` on show and on
  every width change, back to 100% when it becomes a tab). Rejected: the phone layout (a marketing page with "Open
  App", no player); overriding Spotify's `min-width` with CSS (the page fits but the library column takes over half
  the panel and the main view is cut off; tried at 440 and 480); zooming any narrower than 0.7 (text too small).

## 2026-12-07 — Side apps (Claude)
- **Asked:** a sidebar with fast access to apps like Opera's, in Wisp's look (without opening Opera to copy it).
- **What:** a new feature switch `.sideApps` (Power tools, on by default). `BrowserCore/SideApps/SideApp.swift`
  (`SideApp`, `SideAppSettings` in `BrowserSettings.sideApps`, `SideApps`: add without duplicate hosts, suggestions,
  move, width clamp, which loaded apps to unload). Shell: `SideApps/SideAppsHost.swift` (per window, made on the
  first click), `SideAppsViews.swift` (`SideAppsBar`, `SideAppPanel`, the "+" card), `SideAppsSettings.swift`,
  `BrowserWindowModel+SideApps.swift`; placed by `ContentColumn`.
- **Where:** a 40 pt bar on the window's far edge, opposite the sidebar (right for left sidebar and compact
  layouts, left for a right sidebar, below the window buttons). The open app's panel docks between the bar and the
  page, next to Notes/Assistant if one is open. Rejected: inside Wisp's sidebar (it already holds favorites, tabs
  and Spaces, and a panel there would squeeze the tabs); a floating panel over the page (chat beside what you're
  reading is the point).
- **Look:** ink on neutral like the rest of the chrome: the site's favicon is the only color, the open app gets the
  selected-tab pill, unread counts (from the title, `BadgeCount`) are small ink badges, and a loaded-but-hidden app
  gets a Dock-style dot. Rejected: Opera's colored tiles.
- **Not tabs:** each app is a `BrowserTab` + `TabWebController` outside every store, with `SideAppsHost` as its
  delegate: no History, no session, no tab sleep. Pop-ups (sign-in windows, `_blank` links) go to the window model
  and become real tabs. "Open as tab" hands the live controller to the model (`adoptAsTab`), so nothing reloads.
- **Memory:** nothing exists until an app is clicked. Closing the panel keeps the app loaded so it keeps getting
  messages, up to `keepLoaded` (default 3, the one on screen included); older ones unload. Settings offers 0/1/3/5.
- **Profile:** the Space's profile at the app's first load, so it shares that Space's sign-ins.
- **Phone layout** (per app, on for Instagram's suggestion): an iPhone Safari user agent, set in `didCreate`
  before the first load. Rejected: always mobile (Gmail and Discord's phone sites are worse in a 400 pt panel).
- **Per window:** each window has its own copies. WhatsApp Web allows one session at a time, so a second window's
  WhatsApp asks to "Use here". Rejected for now: one app-wide host whose web views move between windows.
- `ResizeStrip`/`ResizeStripView` (SidebarResizeHandle.swift) are now internal so the panel reuses them.

## 2026-12-07 — Favorites are big buttons again, filling the row (Claude)
- **Asked:** bring back the Arc-style big buttons for pinned sites (favorites). This replaces "one or two favorites
  are rows" from Quiet chrome below.
- **What:** favorites are always tiles (50 pt tall, 22 pt icon). Columns are `min(count, perRow)` flexible ones, so
  one favorite is one wide button and two split the row, like Arc; `perRow` is 3–6 from the sidebar width.
- **Rejected:** the old adaptive 50–80 pt columns (one or two tiles sat small on the left, which is why they became
  rows); rows (they read as tabs, not as Arc's pinned buttons).

## 2026-12-07 — Wisp's video window (Claude)
- **Asked:** a Wisp picture in picture instead of macOS's.
- **What:** Picture in Picture (menu, "/", auto when you switch away from a playing video) moves the tab's own
  `WKWebView` into a floating `NSPanel` (`Shell/VideoWindow/VideoWindowController.swift`: above other apps, on every
  desktop, non-activating, keeps the video's shape) and runs `VideoWindowScript.enter` (Features/MediaControls) to pin
  the site's player over the page. Back to tab / ✕ / ⌘W move the web view back (no reload) and undo the script.
  Setting: `ConvenienceSettings.floatingVideo` (`.wisp` default, `.macOS` keeps the old `requestPictureInPicture`).
- **Why move the whole page:** WebKit can't hand one `<video>` to another view, and macOS's window hides the
  site's controls, captions and quality menu. Moving the page keeps all of that and costs nothing extra (the page
  was alive anyway); the tab is kept awake while it floats (`sleepCandidates`, `sleepTab`).
- **Which box is "the player":** climb from the `<video>` while the box is the video's size (±6 px); a box with
  black bars counts only if it's positioned (players overlay their controls; plain columns don't); collapsed
  wrappers are stepped over. Ancestors lose `transform`/`filter`/`contain` (they would trap `position: fixed`).
  Styles go in one constructed style sheet (`adoptedStyleSheets`), which a page's CSP can't block, plus data
  attributes; `exit` removes both. Tested in off-screen web views (transformed column, letterboxed player, no video,
  paused video for the auto case).
- **Rejected:** cropping and scaling the full-size page in the window (clicks land in the wrong place under layer
  transforms, and the page would stay laid out at full size); the Fullscreen API (WebKit makes its own window);
  pinning only the `<video>` (loses the site's controls and captions).
- **Trade-offs:** the page re-lays out at the window's size underneath the player; a full navigation in the window
  drops the pinning (the page shows normally). One video window at a time across Wisp's windows.
- **Fixed the same day (YouTube showed its whole page):** climbing to the *highest* same-size box picked YouTube's
  `#player` layout slot. When the page got narrow in the window, YouTube moved its player out of that slot and hid the
  slot, so the pinned box was 0×0. Now the climb stops at the first positioned box that also holds other visible
  children (the site's controls: YouTube's `#movie_player`). A `MutationObserver`, only while floating and
  disconnected by `exit`, re-marks the chain when the site moves the player. Wrappers between player and video get
  `data-wisp-video-inner` (fill the player; YouTube's has no height). The chain also loses `container-type` and
  `content-visibility`. Found by loading YouTube in an off-screen web view (a throwaway probe, not kept: it needs
  the network); the pattern is in `followsAPlayerTheSiteMovesOnResize`, which fails without the stopping rule.
- **Controls moved to a pill (same day):** the full-width strip along the top (✕, back to tab, title) covered the
  site's own top buttons. On a plain `<video controls>` page WebKit's controls put full screen and picture in picture
  top-left and volume top-right, right under Wisp's ✕, and while the pointer was over the window the strip also took
  their clicks. Now Wisp shows only a small pill (✕ and back to tab, no title) at the top middle, which neither
  WebKit's nor YouTube's controls use, and only the pill takes clicks; drag the pill to move the window.
  Rejected: reading where the site's buttons are and dodging them (fragile across sites); a title bar above the
  video (changes the window's shape and adds chrome).

## 2026-12-07 — Quiet chrome (Claude)
- **Asked:** make Wisp look simpler while keeping its personality. The user picked all seven suggestions.
- **What changed:** the sidebar's bottom row keeps only the Spaces (quick settings and "Show all tabs" behind one
  "…"; sound and downloads still appear while in use); one ink accent (`WispPalette.accent`) replaces the Space
  color as the window tint, and the current Space is a filled ink dot; the Space header is the name alone, sentence
  case, in `.wispTitle`; the address pill hides Shields and the extensions menu until the pointer is over it
  (Shields stay when off for the site); the mini player
  shows only with a song, and "Connect to the Spotify app" moved to Settings ▸ Power tools.
- **Why:** the sidebar had color and controls everywhere at rest (purple accents, six icons in the bottom row, a
  "Spotify is open" card, three icons on the address). Ink on neutral with color only where it means something
  (favicons, cover art, warnings) is calmer; Wisp's personality stays in its wide type, the wind motif, the start
  page and the motion.
- **Space colors** still set `model.theme` (start page backdrop, onboarding); they just no longer tint controls.
- **The address pill keeps the hidden buttons' room**, so the address never shifts or re-truncates on hover.
  Rejected: shrinking the text's room at rest (the site name jumped when the pointer arrived).
- **The "…" is the quick settings panel** with "Show all tabs" added, not a new menu. Rejected: moving quick
  settings into the ⚡ quick menu (that card is for page tools, and a panel inside a menu needs two clicks).
- **Rejected:** hiding the mini player's controls behind hover too (it already only shows while there's a song).

## 2026-12-07 — Faster page loads: site hiding by address, and no ticking mini player (Claude)
- **Asked:** load pages faster than Search (searchbrowser.app, another open-source WebKit browser).
- **How it was measured:** a local "link race" server (two hosts, 127.0.0.1 and localhost, so every hop is
  cross-site with a process swap). Each page clicks its own "Next page" link in JavaScript and reports Navigation
  Timing from the click: nav start, request, response, `<head>` script, DOM interactive, first paint, load. Median
  of 25–30 hops, only hops where the page was visible. Wisp Release build with the user's real profile (Shields on,
  Vimium and a JSON formatter installed), Search in an empty test profile (no extensions). Numbers in PERFORMANCE.md.
- **1. Site hiding by address** (`ContentBlockerListBuilder.siteDocumentFilter`, converter version 5). Element
  hiding meant for one site was compiled as `url-filter ".*"` + `if-domain [sites]` + `css-display-none`. WebKit
  then has to evaluate every such rule on each page load, and its cache for that is per page process, which a
  cross-site load replaces. Now each site's rule is `url-filter "^[^:]+://+([^:/]+\.)?site\.com[/:]"` +
  `resource-type ["document"]`: the same pages, but WebKit matches the address instead of running every rule.
  Exceptions (`#@#`, `$elemhide`) are unchanged. Effect: about 13 ms less per load (blocking + cookie lists), from
  80 to 66–68 ms in the race. Tested with unit tests on the filter and an off-screen `WKWebView` test that hides on
  the site and its subdomains only.
  - Rejected: joining many sites' selectors into fewer rules (one bad selector would void the whole rule).
- **2. The mini player's motion runs in Core Animation** (`Features/MiniPlayer/LayerMotion.swift`). Its aura
  (`MeshGradient` in a 24 fps `TimelineView`) and the vinyl label (30 fps) made AppKit lay out the whole window on
  every tick: with a song playing, Wisp's main thread was ~40% busy while idle. Now the aura is three still frames
  of the same mesh, drawn once with `ImageRenderer` and cross-faded on 9 s and 14 s cycles, and the label is drawn
  once and turned by a `CABasicAnimation`. Both stop when motion is off or Reduce Motion is on, as before.
  - Rejected: hosting the animated view in its own `NSHostingView` (tried; the outer window still re-laid out on
    every tick).
  - Visual trade: the aura blends between frames instead of moving its mesh points, and the label no longer tracks
    the song's position (it rests where it stopped). Checked in a small test window with the same code: the mesh
    drifts, the label turns the right way up, both hold still when paused and pick up again. Main thread there:
    0% busy (old `TimelineView` version in the same window: ~4%, 5% CPU).
- **3.** `AssistantAvailability.status` keeps its answer for 5 s. It cost ~2 ms per call and was asked on every
  title change (automatic tab names) and every command-bar keystroke.
- **What's left, and what was ruled out** (so nobody repeats it): Wisp still starts navigations ~8–10 ms later than
  Search (nav 20–23 vs 12–13 ms) and finishes ~10–15 ms later (66–73 vs 54–58).
  - Wisp's own code is not it: the navigation decision is done ~3 ms after the click, and a Time Profiler trace
    showed Wisp's main thread idle (not blocked) until the page starts.
  - Not Wisp's ~15 page scripts (removing them all: no change to nav start, ~3 ms off paint), not the per-Space data
    store, not the swipe-back snapshots, not the window size, not the blocking lists (~2 ms), not other open tabs.
  - Extensions cost ~9 ms of finish time but nothing at start (Vimium's content scripts are ~270 KB parsed in every
    frame). Search's test profile has none, so that part of the gap is the user's choice, not Wisp.
  - A bare `WKWebView` app with every one of Wisp's settings copied starts in ~10 ms and loads in ~51 ms. The
    rest happens inside WebKit's page process for reasons not found yet.

## 2026-12-01 — Faster page loads and fewer awake tabs (Claude)
- **What:** the user asked for faster page loads and much less memory per tab. Four changes:
  1. **Preconnect from the command bar** (`PrefetchPolicy.preconnectTarget`, `WebProfile.preconnect(to:)`,
     `WebEngine/ServerPreconnector`): while you type, the top row's server gets a connection in WebKit's own
     pool, so Return skips DNS + TCP + TLS. Only for rows you're likely to open: a page from history or bookmarks,
     or the search engine when the top row is a search (its root URL, never the query). A typed address you've
     never visited isn't contacted half-typed. Part of "Connect early" (same off switches: Off, Low Power, Low Data,
     critical memory). Both command-bar modes, since nothing is swapped in.
  2. **Pointing at a tab without a live page** (asleep, or not opened since launch) preconnects to its site.
  3. **Smaller awake budget:** 4 / 8 / 12 background tabs (under 12 GB / under 24 GB / above), was 6 / 12 / 24.
     Each awake tab keeps a whole page process; a sleeping one costs a snapshot and a reload.
  4. **Sleep snapshots on disk** (`BrowserCore/Performance/SleepSnapshotStore`, Caches, one serial queue,
     cleared at launch, pruned when a sleeping tab is closed). Read back only to cover a waking tab and for the
     tab overview. Private windows keep theirs in memory so nothing private is written down.
- **Private API:** `-[WKWebView _preconnectToServer:]` (Safari's address-bar preconnect), behind
  `instancesRespond(to:)`; without it nothing happens. It's called on a web view that never loads anything (no
  web content process), one per profile, made on first use, so the connection lands in that profile's data
  store. Checked with a probe: a raw TCP listener saw the connection.
- **Rejected after measuring** (probes, 2026-12-01, see PERFORMANCE.md):
  - `-[WKProcessPool _warmInitialProcess]` (start a page process when the command bar opens): no gain once
    macOS is warm (first load ~90 ms cold vs ~110 ms warmed); only the very first launch after boot was slow.
  - Turning on WebKit's DNS prefetching (`_setDNSPrefetchingEnabled:`): the setter doesn't change the value in
    this WebKit, so it would be a dead switch.
  - Merging Wisp's script content worlds into one: each extra world costs ~0.4 MB per page, and the first
    world's cost (~3 MB) is mostly JavaScript start-up a real page pays anyway. Saving ~2 MB per tab didn't justify
    weakening the separation between features' scripts.
  - `URLSession` warm-ups (a different connection pool, as before).

## 2026-12-01 — Page notes are ink pills, and Focus floats its pill (Claude)
- Every short note floated over a page uses one look: `.wispPagePill()` (`DesignSystem/PagePill.swift`), a capsule
  that's always `WispPalette.night` with white text and a faint white ring, plus a soft shadow (not `ink`, which is
  white in dark mode: a dark-mode Wisp still shows mostly white pages, and a white pill vanished on them), its action as `.wispPillAction` (a lighter
  capsule on the ink) and its ✕ as `WispPillCloseButton`. Used by `HelperChip` (typed text, reading position, Live
  Text), `PageNoteChip` (translation, zap, watch pick, tidy offer, short notes), the discovery `InkChip`, the Chrome
  Web Store `ExtensionStoreChip` and `FocusPill`. Why: glass chips took on the page's colors and were easy to miss;
  ink reads on any page and matches "ink on neutral".
- Focus mode no longer reserves a 30 pt strip above the page. The page fills the window (6 pt margin) and
  `FocusPill` floats over its top edge. `windowControlsHaveRoom` is now false in Focus, so the window buttons hide and
  come back through `WindowControlsPeek` (only the buttons there; no sidebar toggle or back/forward in Focus).
- Rejected: keeping glass with a stronger border (still blends on busy pages); the Space accent as the pill color
  (color would mean nothing here); putting the Focus pill at the bottom (it would stack with the page notes).

## 2026-12-01 — Liquid silver instead of a shine, and green links (Claude)
- The quick menu's lit row is now `WispLiquidSilver` (`DesignSystem/Brand/WispSilver.swift`), replacing
  `WispSilverShine`. The sweep that ran every time you pointed at a row got annoying. Now soft pools of light and shade
  drift slowly (7–11 s loops, out of step), the brightest pool trails the pointer (eased a little each frame by
  `LiquidFollower`), and a faint silver aura glows around the row. It's one `Canvas` in a `TimelineView` at 30 fps,
  only while a row is lit, and paused when motion is off or Reduce Motion is on.
- `.wispLink` text is now `WispPalette.link` green (`Brand/WispLinkGreen.swift`) instead of the window's tint. In Breeze
  the tint is black or graphite, so links looked like plain text; in a Rose Space they were red. Green means "you can
  press this" in every Space. This fits "color only where it means something".
- Rejected: following the pointer exactly (looked like a cursor highlight, not metal); a looping shimmer (same
  problem as the sweep); tinting links per Space (back to red links).

## 2026-12-01 — Silver Space color, and the quick menu in Wisp's type (Claude)
The quick menu was restyled to look like Wisp rather than a stock menu, and a "shining silver" Space color was added
for people who found the colored accents (the second Space was Rose) too loud.
- `SpaceColor.silver` sits second in the list, right after Breeze, so `Space.suggestedColor` now offers silver for a
  second Space and the onboarding "Personal" Space is silver instead of rose. Existing Spaces keep their colors.
- Silver lives in `DesignSystem/Brand/WispSilver.swift`: `WispPalette.silver` (an adaptive gray-blue accent that
  reads on both light and dark), `silverSheen(dark:)` (a brushed-metal gradient), `silverInk(dark:)` (for small
  headings and the mark), and `WispSilverShine` (the sheen plus a highlight that sweeps once when it appears, only
  when the motion setting allows ambient motion; nothing repeats, so it costs nothing at rest).
- Breeze stays black and white. It's the brand look (DECISIONS "Brand"); silver is an option, not a replacement.
- The quick menu uses its own row style (`QuickMenuRowStyle`) instead of `WispMenuRowStyle`: rounded type, icon chips
  with the silver sheen, keycap shortcuts, expanded uppercase headers and a "Quick menu" title with the Breeze mark.
  The hover is the silver shine whatever the Space color, so the menu looks the same everywhere.
- Rejected: an animated shimmer that loops (always-on animation costs CPU and distracts); tinting the menu with the
  Space accent (with Rose or Sunset it went back to the red look the user didn't want).

## 2026-12-01 — Quick menu: study and developer tools in one two-column card, ⌥⌘T (Claude)
A ⚡ button in the sidebar's top row (and the compact tab bar, next to back/forward) opens `QuickMenuCard`
(`Shell/Views/QuickMenu.swift`): Study on the left, Developer on the right. Every row is a `WispTool` run through
`BrowserWindowModel.perform(_:)`, the same path as "/" in the command bar, so nothing is implemented twice; the only
extras are Explain selection simply (`explainSelection()`) and Copy link (`copyLink()`), which aren't tools.
Choices:
- Two columns, not one `WispMenuCard`: the full list is ~17 rows, past the menu card's 480 pt cap, so it scrolled and
  hid "All tools". Rows still use `WispMenuRowStyle` and `\.wispMenuDismiss`, so they look and close like any menu.
  The divider between the columns is an overlay on the Study column; a plain vertical divider stretched the card
  to the window's height inside the pop-up host.
- Switched-off tools are hidden (as the menu bar does); tools that need a page are shown dimmed with "Open a page
  first" (as the menu bar disables them), so the menu doesn't change shape as you move between pages.
- ⌥⌘T ("tools") in every preset. ⌘K, ⌘J and ⌘/ are free in Wisp but web apps use them (command palettes, Notion's
  AI, commenting code), and a menu key would take them from the page.
- With the sidebar or tab bar hidden, or in Focus, the shortcut opens the card under the window's top-left corner
  (`QuickMenuCornerAnchor`); `BrowserWindowModel.quickMenu` says which anchor shows it so the card is never drawn twice.
Rejected: a new SwiftUI `Menu` (macOS's menu, not Wisp's); a side panel (too heavy for one click); listing every
tool (that's "/", linked from the card as "All tools").

## 2026-12-01 — Right-click menus watch for clicks instead of covering the row (Claude)
`wispContextMenu` used to lay an AppKit view over its content to catch right-clicks. SwiftUI treats any AppKit view
on top as covering what's under it, even when its `hitTest` returns nil, so a tab row's own click and hover never
fired: the hover ✕ didn't show and tabs could only be closed with ⌘W. Now `RightClickCatcher` sits in the
background with `.allowsHitTesting(false)`, and one app-wide local event monitor hands each right-click (or
Control-click) to the smallest catcher under the pointer (`bounds` and `visibleRect` must both contain it, since
`visibleRect` alone can reach far past a SwiftUI-hosted view). The click still goes on to whatever is under it. The
pop-up card's window-sized `OutsideClickMonitor` is kept out of SwiftUI hit-testing the same way.
Rejected: a catcher view in front that passes left-clicks on (SwiftUI still sees it as covering the row); SwiftUI's
`.contextMenu` (macOS's menu, not Wisp's card).
Note for testing: after Escape closes a card or the command bar while the pointer is on it, AppKit hides the cursor
until the mouse moves and SwiftUI pauses hover until then. A real mouse brings it back at once; synthetic mouse moves
from automation tools don't, so hover looks dead in automated checks. That isn't a Wisp bug, so there's no workaround.

## 2026-12-01 — Everyday helpers: ten small features, one switch each, nothing made until used (Claude)
Link peek by long-press, auto picture in picture, one sound at a time, typed text put back, reading positions,
highlights, "Where did I read that?", cite this page, due dates, text in images and inline answers. All switches live
in one `ConvenienceSettings` value (`BrowserSettings.conveniences`, tolerant decoding) instead of ten `BrowserFeature`
cases, because they're small helpers inside existing features, not features with menus of their own; each still has
its own switch in Settings. App-wide scripts and stores sit in `Shell/Conveniences/Conveniences.swift`; per-window
state in `ConveniencesWindowState`, made the first time a helper needs it (`conveniencesStorage`).
- **New Features modules `PageMemory` (typed text, reading positions, highlights, page text), `Coursework`
  (page metadata, EventKit) and `LiveText` (VisionKit).** Pure logic is in BrowserCore (`Conveniences/`,
  `Coursework/`, `InlineAnswers/`, `Notes/Highlights.swift`, `Library/PageTextPolicy.swift`). Scripts run in their own
  content worlds (`wisp.pageMemory`, `wisp.linkPress`, `wisp.coursework`), so pages can't read or fake them.
- **Typed text is encrypted with AES-GCM; the key is in the Keychain, read with `LAContext.interactionNotAllowed`.**
  Wisp is ad-hoc signed in development, so every rebuild is a "new app" and the Keychain would ask each time. When
  it would ask, Wisp uses a key for this session only (drafts from before can't be opened; they're 24 h drafts, so
  that's acceptable). No file means no Keychain read at all. Only `isTrusted` input events count, password, card,
  one-time-code, email, search and `autocomplete=off` fields are skipped in the page and again in Swift
  (`TypedTextPolicy`), and number-only text that looks like a card or code is dropped. Rejected: a plain file (typed
  text can be private), the password vault's key (that prompts with Touch ID).
- **Tab sleep's unsaved-text check counts ordinary fields as safe once their text is kept** (`TabWebController
  .keepsTypedText`), so a tab with a kept draft can sleep. Fields whose name looks secret still count as unsaved.
- **"Where did I read that?" is an FTS5 table in the history database (schema v3).** Porter stemming, `bm25` with the
  title weighted 3×, capped at 5,000 pages and 60,000 characters a page. Only after 20 s in front, never in private
  windows, on sites with Shields off, or on mail, bank, health, password-manager, sign-in and government sites
  (`PageTextPolicy`; words are matched whole, so "syntax" isn't "tax"). Clearing history clears it; turning the switch
  off deletes it. Rejected: a separate database (one more file to clear), indexing on load (pages you bounce off).
- **Highlights use W3C-style text-quote anchors** (exact words + 32 characters each side, white space collapsed);
  the same matching runs in Swift (`TextQuoteAnchor`, tested) and in the page. They're stored in `notes.json` by
  `PageKey` (host without www, path, cleaned and sorted query, no fragment). Pages are only searched for highlights
  after you've made one (`wisp.madeHighlights`).
- **Auto picture in picture and one-at-a-time are main-frame only.** Floating needs a user gesture; Wisp's own
  `callAsyncJavaScript` counts as one. Videos with a `srcObject` (calls) are never floated or paused, and tabs using
  the camera or microphone are never paused. Selection is only watched after a tab first plays sound. Rejected:
  frames (embedded players are usually sandboxed and don't allow PiP from a script).
- **Currency rates come from the European Central Bank's daily XML** (`eurofxref-daily.xml`), fetched over an
  ephemeral session only when you type a currency question, cached for a day in `currency-rates.json`, used offline
  after that; with no cache the row says "Rates load the first time you're online". No key, no tracking, no account.
  Rejected: commercial rate APIs (keys, terms, more data sent).
- **Due dates go to Reminders (default) or Calendar via EventKit**, asking only the first time you add one
  (`requestFullAccessToReminders` / `requestWriteOnlyAccessToEvents`). Needs the
  `com.apple.security.personal-information.calendars` entitlement under the hardened runtime and four usage strings in
  `project.yml`. Reminders get an alert a day before. The parser is line based and only offers dates on course pages
  (Canvas, Classroom, Moodle, Blackboard, Brightspace, Schoology, Gradescope, Ed, syllabus/course schedule titles)
  or when you ask ("Find Due Dates").
- **Citations are formatted on the Mac** (APA 7, MLA 9, Chicago 17 bibliography). Titles are kept as published, not
  forced into sentence case (that would lower-case names); a missing author or date is said under the citation.
  The title comes from `citation_title`, then `og:title`, then JSON-LD's headline (Wikipedia puts a description
  there). JSON-LD Organization authors are cited as written; "contributors" authors mean a wiki, so no author is
  cited and the last edit (`dateModified`) is the date.
- **Text in images snapshots what's on screen** and runs `ImageAnalyzer` on it, so paused video frames work too and
  nothing is downloaded again; the analyser is made on first use and freed when the switch goes off. Live Text gets
  3 s; if it finds nothing or runs out of time, Vision's quick text reader (`VNRecognizeTextRequest`, `.fast`) reads
  the words and they're offered to copy, without selection on the picture. Why: on a Mac whose detailed text model
  can't run (seen live: an `e5rt` Neural Engine error), VisionKit fails quietly after ~20–30 s, so the menu item seemed
  to do nothing. Rejected: only Vision (loses selecting words on the picture where Live Text works), and a "No text
  found" note (wrong: the text is there).
- **H for highlight is a plain key in the page.** Extensions like Vimium take plain letters first, so H does nothing
  for their users; right-click ▸ Highlight always works. Not changed yet: a different key would collide with other
  sites' shortcuts, and listening before extensions isn't possible from a content world.
- **Long-press opens Peek after 500 ms (6 px slop)** and swallows the click that follows. ⌘↩ keeps the Peek as a tab
  (handled in `AppController.handleKey`, only while a Peek is open).

## 2026-11-30 — Assistant actions across pages, a stop for looping plans, and "try again" (Claude)
A request like "go on spotify.com, find a song and play it, then go to devpost.com" made the on-device model call
its tools about 50 times (the same open, again and again) until its 4,096-token context was full; Foundation Models
then threw a `LanguageModelError` the chat didn't recognise, so it showed "Something went wrong", and "try again"
was answered as chat because it doesn't start with an action verb.
- **The planner stops a looping model.** `PlanRecorder` allows 14 tool calls and 3 that plan nothing new; past that
  the tool throws and the plan made so far is kept. A context overflow (matched by its description, since it isn't a
  `GenerationError`) also keeps the partial plan, or says "That was a lot to plan at once…" when there's none.
  Rejected: a bigger instruction telling the model not to repeat (it already gets "Already planned. Don't repeat it.").
- **Steps on a page an earlier step opens.** `PageControl.onLaterPage` names the control (`laterRef = -1`); its risk
  is judged from the step's words, and at run time the window waits for the new page, finds the control with
  `PageControlMatcher` and checks it again (a "Play" that is really "Buy" isn't pressed without a confirm, private
  fields are refused). Titles say which site ("Then click “Play” on spotify.com") so a step on the wrong site is
  visible in the plan. Opens after page steps use a new tab so the first page (the song) keeps going.
  Rejected: planning in rounds (plan, run, look, plan again): more model time and a second approval.
- **A site's own search via the built-in bangs** (`SiteSearch`): "open spotify.com" then a search, or typing in its
  search box with submit, becomes one step, "Search Spotify for “…”", on the bang's address; a "click Search" after
  it is dropped. Hosts match after stripping only www./open./search./en./m. (so maps.apple.com isn't apple.com).
- **"Try again", "do that again", "yeah go ahead"** (`ActionDetection.isRetry`) repeat the chat's last action
  request when there is one; otherwise they're chat as before.
- A switch to an empty tab, or to the tab already in front as the first step, is skipped ("go on" grounds a switch).
  A Space switch needs the Space's name or the word "space" in the request ("go to devpost.com" isn't about Spaces).
- **After a search, a click must still be what the step says and name the result.** Seen live: "Play" pressed
  Spotify's player-bar Play, then a playlist's save button. The step keeps what was searched (`searchedFor`); the
  matcher only takes controls the step's word fits ("Play …") and ranks them by how many searched words they name,
  needing at least half, otherwise it waits for the results (and fails after 15 s) rather than press something else.
  Rejected: adding the searched words to the label (a save button naming the song then outscored the hidden Play).
- **Hover-only buttons count as on the page.** Result rows' Play buttons are opacity 0 until hovered; `el.click()` works
  on them. Transparent input fields still don't count (a see-through field is often a trap, not a target).

## 2026-11-30 — Assistant memory: a recap for the chat, and opt-in facts about the user (Claude)
- **What:** two kinds of memory. (1) **In a chat:** the chat keeps reusing one model session, catches it up on what
  it didn't see (a plan that ran) in the next prompt, and when the session nears the on-device model's 4,096-token
  context (estimated at ~11,000 characters) or overflows, starts a fresh one whose instructions carry a recap of
  the chat (`BrowserCore/Assistant/Memory/ConversationRecap`, newest turns first within a budget: 4,000 characters,
  1,500 for a page chat). The action planner gets a 700-character recap too, for "close them". (2) **Memory about
  you:** `AssistantTool.memory`, off by default. "When I ask" keeps only "remember that …"; "Automatically" also
  asks the model, after a message that talks about the user, for facts stated in it. Facts are one sentence written
  to the user ("You're learning Spanish"), stored in `assistant-memory.json` (0600, deleted when empty) by
  `Features/Assistant/AssistantMemoryStore`, and given to the model as "The user is …" (≤ 800 characters, newest
  first). Settings ▸ Features lists them with delete and Forget everything; in a chat, "what do you know about me",
  "forget that …" and "forget everything" are handled by rules (`MemoryCommand`), not the model.
- **Why:** the small model invents facts. Seen in the probe: "You're studying computer science in year 3" for a
  question about recursion. So every learned fact must be grounded in the message (≥ 60 % of its words, by 4-letter
  stems), can't be one-off ("tomorrow", "you want to …"), and a message touching a private topic (health,
  beliefs, money, contact details; `MemoryText.isPrivate`) isn't learned from at all. Private windows neither use
  nor add to memory. One memory for the whole app, not per Space or profile: it's about the person.
- **Rejected:** a new `LanguageModelSession` with a recap for every question (re-reads a long page every time);
  storing memory in the encrypted password vault (Touch ID prompts for something read on every chat; the file
  holds no secrets by rule); learning from browsing history (too much about someone without them saying it);
  letting the model decide what to forget (rules do exactly what was asked).

## 2026-12-01 — Right-click menus, page drop-downs, sharing and the color panel become Wisp's too (Claude)
- **What:** this narrows the "kept native" list of 2026-11-30. The user asked again for *all* pop-ups to be Wisp's.
  - Wisp's own right-click menus (tabs, Spaces, folders, favorites, downloads, extensions, History…): `.contextMenu`
    → `.wispContextMenu` (DesignSystem `ContextMenu.swift`): a Wisp menu card at the pointer. A transparent AppKit
    view over the content takes only right-clicks and ⌃-clicks; everything else passes through. Submenus
    (`WispSubmenu`) open in place inside the card instead of flying out. Rows close the card (`WispMenuRowStyle` is a
    `PrimitiveButtonStyle` that dismisses, then acts); `Toggle`s are check rows. VoiceOver's "show menu" opens it.
  - Menus built in code: `WispMenuItem` + `WispMenuCenter` (window-keyed like `WispAlertCenter`; keyboard: arrows,
    Return, type-to-select; macOS's `NSMenu` where a window has no host, e.g. the mini window).
  - The page's right-click and its drop-downs (`<select>`): WebEngine `PageMenuScript`, a script in Wisp's own content
    world, cancels the default menu and posts what was clicked (link, image, selected text) or the drop-down's options;
    Shell `PageMenuPresenter` builds the Wisp menu. A drop-down waits for the reply (the chosen index), then sets it and
    fires `input` and `change`. Features' items (Explain Simply, Highlight, Select Text in Image) still add `NSMenuItem`s
    to an `NSMenu`: Wisp gives them one with placeholder items carrying WebKit's identifiers and turns what they added
    into Wisp rows; their targets are Wisp objects, so the actions run after the menu closes.
  - Sharing: `WispShare` rows (AirDrop, Messages, Mail, Notes, Reminders, Copy, More…) on macOS's own sharing services,
    in place of the share sheet (`ShareLink`, `NSSharingServicePicker`). "More…" still opens the sheet.
  - `ColorPicker` → `WispColorWell` (swatches and a hex field). A site asking for the camera or microphone gets a Wisp
    dialog (`PageDialogs.askMedia`) instead of WebKit's prompt.
- **Still macOS's, and why:**
  - right-click in text fields and on videos, and any right-click with ⌥ held: spelling, Writing Tools, autofill and
    media controls live in WebKit's menu and can't be rebuilt without private API. ⌥ is the escape hatch for Services
    and Translate on a page.
  - the menu bar and the Dock menu; open/save and print panels; Touch ID; macOS's own privacy prompts (the first time
    Wisp itself uses the camera, notifications…); notification banners; Look Up's popover. These belong to the system:
    they can't be drawn by an app, or shouldn't be (trust surfaces).
  - the web app runner (its own process, no DesignSystem).
- **Why JavaScript for the page menu:** WebKit's menu items act through WebKit's private menu proxy, which goes away
  when the menu closes; calling them later from a Wisp card could do nothing or crash. Rebuilding the actions from
  what was clicked (public API: `startDownload`, `goBack`, pasteboard, `showDefinition`) is safe.
- **Rejected:** restyling `NSMenu` (no public API beyond font); taking WebKit's `NSMenu` and replaying its items later
  (see above); a Wisp file browser instead of open/save panels (loses sandbox-scoped access, iCloud, tags).

## 2026-11-30 — Wisp's own controls everywhere; a short list kept native on purpose (Claude)
- **What:** every control, sheet, dialog and tooltip in Wisp's UI is drawn by Wisp. `DesignSystem` gained
  `ControlStyles.swift` (switch and checkbox `ToggleStyle`s, `.wispPrimary/.wispSecondary/.wispDestructive/.wispLink`
  buttons, `WispProgressViewStyle`, `WispProgressBar/Ring`, `WispSpinner`, `WispFocusRing`), `Fields.swift`
  (`.wispField()`, `WispSearchField`, `WispStepper`), `MenuPicker.swift` (`WispMenuPicker` on `.wispPopover`),
  `Forms.swift` (`WispFormStyle` via macOS 15's `ForEach(sections:)`, `WispLabeledContentStyle`,
  `WispDisclosureGroupStyle`, `WispCard`, `WispSectionHeader`, `WispListRow`), `Sheets.swift` (`.wispSheet`,
  `WispDialog`, `.wispConfirm`, `WispAlert` + `WispAlertCenter` for AppKit code), `Tooltip.swift` (`.wispHelp`),
  `ActionMenu.swift` (`WispActionMenu`), `WispRadioGroup`, and `WispControls.swift`: `.wispControls()` on each window's
  root sets the styles once and hosts sheets, alerts, pop-ups and tooltips. WebEngine gained `PageDialogs.present`
  (pages' `alert()/confirm()/prompt()` through Wisp's dialog) and `WispPageTemplate` (error, not secure, blocked
  pages). The app's `AccentColor` asset went from blue to Wisp's black/graphite. Checklist: `docs/UI-AUDIT.md`.
- **Why:** the user asked for everything they see or touch to feel like Wisp, not macOS parts attached to it. Styles
  set once at the root (rather than a new control at every call site) keep plain `Toggle`/`Form`/`ProgressView` code
  working and make a missed spot fall back to Wisp's look, not macOS's.
- **Sheets in the window:** like the pop-ups (2026-11-29), sheets and dialogs are cards in the window with a soft scrim,
  not macOS sheets dropping from a title bar Wisp doesn't have. A sheet's own confirm shows over the sheet (each sheet
  card hosts one level more). `WispAlertCenter` registers each window's host, so AppKit code can `await` a Wisp dialog
  and still gets an `NSAlert` where there's no host.
- **Accessibility kept:** Wisp's switch, checkbox, menu and stepper give VoiceOver the stock control through
  `accessibilityRepresentation`; macOS's focus ring is off under `.wispControls()` and Wisp's controls draw their own
  in the window's tint; menu cards and sliders take arrow keys.
- **Kept native on purpose:**
  - the menu bar and right-click menus (`NSMenu`): system-wide muscle memory, services, accessibility and speed; the
    menu bar can't be redrawn. Submenus within them stay `Menu`.
  - open and save panels, the share sheet, Touch ID, permission prompts, the color panel: they're macOS's trust
    surfaces (file access, passwords, privacy) and people should recognize them.
  - scroll bars: they follow the user's "Show scroll bars" setting and are already quiet overlays.
  - the History list stays a `List` (styled) for macOS's multi-select, arrow keys and Delete.
  - the web app runner: its own process and app, which can't import DesignSystem, meant to feel like a plain Mac app.
- **Trade-offs:** a Wisp sheet doesn't trap Tab focus as a macOS sheet does; drag to reorder in Settings ▸ Spaces is
  gone with the stock `Form` (Move Up/Down instead); tooltips can't leave the window; if the user picked a system
  accent color in System Settings, macOS uses it for what it still draws (List selection) instead of Wisp's.
- **Rejected:** wrapping every call site in new controls (hundreds of edits, easy to miss one); private AppKit API to
  restyle `NSAlert`/`NSMenu`; a separate `NSPanel` per sheet (same reasons as the pop-ups).

## 2026-11-30 — Places: Study, Dev and Everyday Spaces on paper; tools found in context (Claude)
**What:** Wisp's identity moves from "Arc-style glass with a breeze" to **places**. Each Space has a `SpacePlace`
(`study`, `dev`, `everyday`) that picks the paper, the start page, the order of tools, which tools Wisp suggests and
the words it uses. The Breeze brand (mark, wind lines, Space colors) stays; paper sits on top of it.
- **Per Space, not a global mode.** The user asked for a "student mode" and a "dev mode" that shift with what
  they're doing. Spaces already are "what I'm doing", so the place lives on the Space and switching Spaces switches
  mode with no extra switch to forget. Old Spaces get a guess from their name and icon (`SpacePlace.guess`), saved on
  the next write. Rejected: a global Student/Dev switch (one more toggle, and wrong the moment you change tasks).
- **Paper instead of glass.** Lined paper with a margin (Study), 22 pt graph paper (Dev), warm plain paper with wind
  lines (Everyday). Glass is what every Arc-like browser (Zen, Dia, Arc) looks like; paper reads as "notebook" and is
  cheaper (flat fill). Dark mode is warm charcoal paper, not neutral gray (user's pick). "Paper for each place" off,
  private windows, and Lightweight Mode's solid surface keep the old look.
- ~~**Highlighter selection.**~~ — removed 2026-11-30 (user: the selected tab "is highlighted weird"). The slanted,
  tinted swipe didn't read as a selected row, and without `matchedGeometryEffect` the selection jumped instead of
  sliding. Paper keeps the same soft pill as glass (`WispSelectionPill`), sliding between rows.
  `WispHighlighterShape` stays for the place picker.
- ~~Divider tabs on the outer window edge~~ — removed 2026-11-30 (user: two ways to switch Spaces was one too many).
  The Space icons at the bottom of the sidebar are the one switcher.
- **Hand-written notes use Noteworthy** (ships with macOS). Rejected: bundling a handwriting font (download size,
  licensing).
- **Discovery rules:** one chip at a time, at most once per page moment, after the page has finished loading; ✕
  dismisses a tool's suggestion for good; nothing is recorded in private windows; hints stop after the tool is used.
  Tools are a catalog in BrowserCore (`WispTool`) so search, suggestions and hints share one list.
- **Web Inspector uses private API:** `WKWebView._inspector` and `-show`, each behind `responds(to:)`
  (`WebEngine/WebInspector.swift`). There's no public way to open the inspector from code. If either is missing, the
  tool shows a note: right-click the page and choose Inspect Element. `isInspectable` stays the public switch.
- **Rejected identity directions** (shown to the user as mockups first): "Tailwind" (a wind-tunnel, motion-heavy
  look) and "Study Hall" (student-only, which the user turned down for a mode per task).

## 2026-11-30 — Study tools: four features in a `Study` module, sessions built on Focus (Claude)
**What:** Quiz me, Explain simply, Lecture mode and Study sessions are four `BrowserFeature`s (`studyTools`), all on
by default, with Settings ▸ Study. Quiz me and Explain simply are also assistant tools (`.quizzes`, `.explainSimply`)
that only allow off / when I ask (they never run by themselves). Pure logic lives in `BrowserCore/Study/`
(SM-2 scheduling, decks, quiz building and answer checking, explanations, timestamps, transcripts, the study
session state machine, school hours, the study log); page scripts in `Features/Study`; screens in `Shell/Study/`.
- **SM-2, not FSRS.** Ease 2.5 (floor 1.3), "Again" relearns in 10 minutes, intervals capped at a year. Small, well
  known, and easy to test; FSRS needs fitted weights per user. Decks are per Space in `study-decks.json` (0600,
  atomic), capped at 2000 cards a Space, de-duplicated by the card's front.
- **The model writes study items; code builds the quiz.** The model returns question / answer / wrong answers
  (`@Generable`); `QuizBuilder` decides which are multiple choice and which are short answer and shuffles choices
  with a seeded generator. Short answers are checked with a typo allowance (1–2 edits by length), not the model.
  Rejected: asking the model to judge answers (slow, inconsistent).
- **Explain Simply's menu item uses a `WKWebView` subclass (`WispWebView`) overriding `willOpenMenu(_:with:)`.**
  Public AppKit API. A selection menu is recognised by WebKit's item identifiers (`WKMenuItemIdentifierCopy`,
  `…LookUp`, `…SearchWeb`, `…Translate`); if WebKit renames them, the item just doesn't appear (View ▸ Explain
  Simply and the assistant starter still work). Rejected: a page script posting the selection on `contextmenu`
  (runs on every right-click on every page). The card is a `.wispPopover` anchored to the selection's box, read in
  Wisp's own content world.
- **Lecture mode's transcript:** first the video's own caption track (`textTracks`, any site); on YouTube, the
  caption file listed by the player (read-only lookup in the page's world, because the player response only lives
  there; only `https://*.youtube.com/api/timedtext` links are fetched); last, YouTube's transcript panel (opened by
  clicking its button). Rejected: YouTube's private APIs or a third-party service. Live check 2026-11-30: the caption
  file now comes back empty without YouTube's own player token, so the panel is what works; the script reads both its
  2026 markup (`transcript-segment-view-model`) and the older `ytd-transcript-segment-renderer`. While YouTube shows an
  ad (`#movie_player.ad-showing`) the panel keeps the lecture's time instead of the ad's.
- **SM-2 tweak:** "Hard" on a card seen for the first time brings it back in an hour, still new, so the four buttons
  read 10 min / 1 h / 1 day / 4 days instead of Hard and Good both saying "1 day".
- **Per-site playback speed is a small user script (`PlaybackSpeedMemory`) installed only while Lecture mode is on.**
  It carries only the remembered speeds, applies them when a video loads or plays, and saves a speed only when it
  changes within 4 s of a real click or key press, so sites resetting to 1× aren't taken as your choice. 1× is
  forgotten rather than stored. This is the one study feature that costs something on every page while on (a
  few hundred bytes of script); it costs nothing when Lecture mode is off.
- **Study sessions reuse Focus's blocking.** During a work block `PowerTools.applyFocusBlocking` blocks the Focus
  list (when no Focus session is running) with a "You're studying" card; the window layout doesn't change. The
  session is dates, not a ticking counter (one sleeping task to the next phase end), so it survives sleep and
  relaunch (UserDefaults). A finished break waits in "ready" instead of starting the next block, so time away isn't
  counted as study. Only daily totals are kept (84 days). The end-of-block notice shows in the window; a system
  notification is sent only when Wisp isn't in front.
- **School hours gate daily site limits** (not Focus): with Study sessions on and school hours set, `SiteTimeTracker`
  only counts and blocks inside them. Hours past midnight belong to the day they start. Rejected: a separate
  schedule per limit (more settings than students need).
- **Lecture notes are stored in `notes.json`** (`NotesFile.lectures`, keyed by video), so they show in Notes ▸ Videos
  and are backed up with the other notes. Rejected: a separate file (another store to load).
- **Page-script tests are in `Tests/FeaturesTests/StudyPageScriptTests.swift`**, next to the other Features modules'
  web-view tests (WebEngineTests can't import Features modules).
- Not done on purpose: class Spaces and templates.

## 2026-11-30 — The assistant does things in the browser: tool calls that only plan, run after approval (Claude)
**What:** Two new assistant features with the usual modes (`AssistantTool.tabActions` "Tab and Space actions",
`.pageActions` "Actions on pages"; off / when I ask / automatically, default when I ask). A request typed in the
assistant panel (or "?…" in the command bar) that starts with an action verb (`ActionDetection`) goes to
`ActionPlanner` (Features/Assistant), which gives the on-device model up to 8 tools through Foundation Models'
tool calling (`LanguageModelSession(tools:)`): `tabs` (show, close, pin, unpin, mute, unmute, sideBySide),
`moveTabs`, `switchSpace`, `open` (address or search), `navigate` (back, forward, reload, Reader), `click`,
`typeText`, `scrollTo`. **The tools never act.** Each call goes to `ActionPlanBuilder` (BrowserCore), which checks
it and adds a described step to an `ActionPlan`, and replies to the model ("Planned: Close 2 tabs." or why not).
The plan shows as a card in the chat (`ActionPlanCard`); `ActionRun` (BrowserCore) decides order and pauses, and
`BrowserWindowModel+Actions` does the steps. Page steps use `WebEngine/PageActionsScript` in its own content
world: it lists visible buttons, links, fields and headings (`PageControl`), keeps the elements as `WeakRef`s in
that world, and acts by index, re-checking the element's label first so a changed page is never acted on.
**Risk:** every step is `safe` (switch, open, scroll, pin, mute, typing without submitting, plain clicks),
`undoable` (close, move: Undo reopens or moves back) or `confirm` (a click whose label says buy, pay, order,
send, post, delete, subscribe, sign out… or a submit button of a form that isn't a search; typing with submit
into such a form). A confirm step always stops the run and asks with a button that names it, in every mode.
Automatic mode runs a plan at once only when every step's feature is automatic, and still stops at confirms.
The assistant never types into password, card, bank or one-time-code fields (checked in Swift and again in the
page script).
**Why it's shaped like this (from probing the real model, 4,096-token context):** the model reliably picks the
right tool and passes the site words the user said ("youtube.com"), but its tab numbers are often off, and it
likes to add steps nobody asked for ("switch to a tab" before clicking, a search for "cart"). So: (1) the tab
list in the prompt is just numbered titles and sites, and `TabSelector` resolves words deterministically
(site labels, aliases like youtu.be, "current", "all", "these" = tabs picked with ⌘-click; most recent first
with a count); the model's numbers only win when the user's own words contain a number. (2)
`ActionGrounding` keeps a step only when the request has a word for that kind of action. (3) Page controls are
never sent to the model: it names the button or field as the user did and `PageControlMatcher` finds it (exact,
prefix, phrase, all words; prefers on-screen and the right kind). This keeps prompts small and means a made-up
control can't be clicked. Probe: `WISP_MODEL_PROBE=1 swift test --filter ActionPlannerProbe` (13 requests, all
right after the fixes, about 3–5 s each).
**Rejected:** letting tools act directly (no approval, and the model's extra steps would run); one
`@Generable` plan instead of tool calls (no way to tell the model a request failed so it can retry); sending
the page's control list to the model (too many tokens, and it invents labels); closing tabs by archiving (the
user said close; Undo reopens them instead); a single switch for all actions (page actions are riskier, so they
get their own mode). Split view shows two tabs, so "three side by side" shows the first two and says so.
**Not yet:** "find the cheapest of these and pin it" (needs reading several pages, like Compare Tabs, inside a
plan); acting inside frames; select menus.

Added after the in-app check: the request beats the model when picking tabs. If the request names a site by its
own name ("YouTube", not "about"), steps only touch that site's tabs, and all of them when the request says
"… tabs" or "all"; the model's `count` is ignored unless the request says how many ("last two", "3"); and a
repeated close/pin/mute/move call drops tabs already planned. Rejected: asking the model to retry with a
correction (slower, and a 3B model repeats the mistake), and adding the tab list to the tool's guide strings
(spends context the tab list already uses).

## 2026-11-30 — Tab folders as an overlay on the flat tab order; multi-select on the store (Claude)
**What:** `BrowserCore/TabFolder.swift` (`TabFolder`: id, name, pinned, collapsed; `TabListItem`; `TabFolder.items`), `TabMultiSelection.swift`, `TabStore+Folders.swift`. A tab names its folder (`BrowserTab.folderID`); the store keeps a folder's tabs next to each other in `tabs` and gives them the folder's pinned state (`normalizeFolders()`, run after every change to order or membership; it returns at once when there are no folders). A folder shows where its first tab is. Folders don't nest. An empty folder has no place in the order, so it shows at the top of its section. Dragging a tab onto a folder's tab joins the folder, onto a loose tab leaves it (the same "adopt the target" rule as pinning); dropping on the folder's row adds at the end; dragging the folder's row moves the whole block (a tab in another folder stands for that folder). Pinning one tab takes it out of its folder. Multi-select lives on each Space's `TabStore` (`multiSelection`), separate from the tab in front: ⌘-click toggles (the first one also picks the tab in front, like Finder and Arc), ⇧-click picks the visible range from the anchor, a plain click or Escape clears. Right-click or drag on a picked tab acts on all picked tabs (`actionTargets(for:)`); on an unpicked tab, just that one. Saved as `TabSnapshot.folderID` and `SpaceTabsSnapshot.folders` (both optional, so older sessions decode and older builds ignore them). UI: `Shell/Views/TabFolderViews.swift`, `BrowserWindowModel+TabGroups.swift`; new Wisp icons `.folder` (with the wind line) and `.disclosure`. The compact bar shows a folder as a chip that opens its tabs beside it.
**Why:** Everything else (⌘1…9, Control-Tab, sleep, archive, Tidy Tabs, split view, the compact bar) already works on one flat list; an overlay kept all of it working with one fix-up function instead of rewriting each. Folders per Space follow from living in each Space's store. Keeping the multi-selection on the store means closing a tab or switching Spaces can't leave stale picks.
**Rejected:** a tree of items (folder → tabs) as the store's source of truth (every order-based feature would need rewriting); folders holding ordered member lists (two orders to keep in sync); remembering an emptied folder's spot (more state for a rare case; it moves to the top of its section instead); nested folders (Arc doesn't, and they make drag targets ambiguous); auto-deleting a folder when its last tab leaves (you may be about to drop tabs back in).

## 2026-11-30 — Space switch slides side to side with a gust (Claude)
**What:** Switching Spaces slides the sidebar's page (the Space's name and tabs) a full width: the old page goes
out one side while the new one comes in from the other, side by side (`Shell/Views/SpaceSlideTransition.swift`, a
custom `Transition`). While moving, each page stretches up to 7% and blurs up to 5 pt, with thin wind lines trailing
behind it (strongest at the back), so the switch reads as a gust. The movement is the `withMotion` spring around the
switch, so Calm, Snappy and Off apply. Reduce Motion gets a plain fade; Lightweight Mode skips the blur. Wrapping
from the last Space to the first with ⌘⌥→ or a swipe still slides onward (`switchSpace(to:direction:)`).
**Why:** the user found the old switch felt like the lists morphing into each other, not moving sideways. The two
problems that sank the first push version are fixed at their cause: the transition reads the direction from the
model when it runs (not the stale value captured when the leaving page was last drawn), and each page is handed its
own Space and `TabStore`, so the leaving page keeps showing its own name and tabs instead of the new Space's.
**Rejected:** a Metal directional-blur shader (needs a compiled `.metal` file, which `swift test` can't build);
copies of the list as motion trails (doubles the views and the selection highlight's matched geometry); slowing the
switch to show the effect off (the everyday spring keeps switching quick).

## 2026-11-30 — Tidy Tabs sorts into folders (Claude)
**What:** Tidy Tabs' "Sort into Folders" turns each topic group into a regular folder named after it
(`TabStore.sortIntoFolders`, BrowserCore/`TabStore+Tidy.swift`). It only looks at loose regular tabs: pinned tabs and
tabs already in a folder stay put. A group named like one of your regular folders (case-insensitive) joins it. "Other"
and one-tab groups stay loose, below the folders; your other folders sit between. Split tabs go together into the
folder the first of them was grouped in. The new folders close, except the one holding the tab in front.
**Why:** Folders now exist, and sorting into them is what makes a crowded Space short again; just reordering left the
list as long as before. Leaving folders you made alone means a second tidy never undoes your own sorting.
**Rejected:** re-sorting tabs already in folders (would tear up hand-made folders); one-tab folders (not tidier);
leaving the folders open (the list barely gets shorter); keeping the old "sort in order" button beside it (two
buttons that do nearly the same thing).

## 2026-11-30 — Sidebar resizing with an AppKit strip, and the peek's hover checked by position (Claude)
**What:** The sidebar's inner edge has an 8 pt AppKit strip (`SidebarResizeHandle`) that drags its width (240–420 pt since 2026-12-07, was 200: narrower crowded the bottom row and tab titles; `BrowserSettings.sidebarWidthRange`); double-click resets to 248. While dragging, the width lives on the window model (`sidebarLiveWidth`) and is saved once on release. The sidebar that slides in when hidden (`SidebarPeek`) uses the same width and has the same strip. Its "pointer left, slide away" now comes from `PointerPresence`: a tracking area plus a check of the pointer's position every 150 ms, only while the peek is on screen. The hot zone uses the existing `HoverZone`. It stays while a Wisp pop-up is open (`WispPopoverState.isOpen`) or a visible child window, menu, tab drag, edge drag or the Space sheet is up.
**Why:** SwiftUI's `onHover` missed exits in common cases (the card appearing under a still pointer, the pointer leaving through the window's edge, the pointer resting in the 6 pt gap around the card, another app in front), so the peek stayed open over the page. A position check can't miss. Wisp's pop-ups are now drawn inside the window rather than as child windows, so the old "child windows open" test no longer kept the peek up for them; hence the pop-up count. For the strip, the sidebar's empty space drags the window (`isMovableByWindowBackground`), and only an AppKit view can opt out (`mouseDownCanMoveWindow`) and own the resize cursor.
**Update, same day:** in full screen macOS keeps the title bar in an always-visible child window (`NSToolbarFullScreenWindow`), so "a visible child window is open" kept the peek up forever in full screen. Child windows whose class name contains "FullScreen" no longer count (checked by name: there's no public type to test against; if the name changes, the peek would only stay up in full screen again, nothing worse).
**Rejected:** a SwiftUI `DragGesture` (fights the window drag); saving the width on every drag frame (writes settings ~60 times a second); a separate width for the peek (the user expects the hover sidebar to match the pinned one).

## 2026-11-30 — The assistant's thinking animation is wind, not a spinner (Claude)
- **What:** `DesignSystem/Brand/WispThinking.swift`: three motif curves drawn in one `Canvas` inside a `TimelineView`
  (paused when motion is off or Reduce Motion is on), each with a short gust of `.tint` running along it a beat apart,
  and the label in a moving gradient. Three sizes (row, panel, sheet). Used by the assistant panel, Tidy Tabs, Compare
  Tabs and download naming; Reader's HTML summary card gets the same look in CSS (an SVG with SMIL gusts as the label's
  `::after`, `background-clip: text` shimmer, both still under `prefers-reduced-motion`). Replaces the earlier
  `WispThinkingDots` and the `ProgressView`s.
- **Why:** the user asked for a thinking animation; the brand's wind lines say "the assistant is working" where a
  spinner says "loading", and they match the breeze the answer then arrives on (`BreezeText`).
- **Rejected:** pulsing dots (generic, and what chat apps all do); Lottie or video (a dependency, and heavier).

## 2026-11-29 — Wisp pop-ups drawn in the window instead of macOS popovers (Claude)
- **What:** `DesignSystem/Popover.swift`: `.wispPopover(isPresented:placement:)` marks a button with an anchor
  preference; `.wispPopoverHost()` on `BrowserRootView` draws the open one as a `.wispSurface` card with a shadow, placed
  below or above the button (flips when there's no room, kept inside the window). A local `NSEvent` monitor (while a card
  is open) closes it on a click outside, letting the click through; a hidden Escape button closes it too. A transparent
  SwiftUI tap catcher was tried first and never fired in the app: the page and the window's drag areas are AppKit views. `DesignSystem/Controls.swift`: `WispSwitch`, `WispSegmentedPicker`, `WispSlider`,
  `WispThinkingDots`, `.wispText` and `.wispPill` button styles, `WispDivider`, all following `.tint` (the Space's
  accent) and the motion setting. Every `.popover` in Shell moved over; the assistant side panel uses the new controls.
- **Why:** the user asked for the macOS-looking pop-ups (quick settings, the assistant panel) to look like Wisp, and for
  all pop-ups to match. `.popover` always brings macOS's arrow, frame and material.
- **Rejected:** a borderless child `NSPanel` per pop-up (Liquid Glass in a separate transparent window has nothing to
  sample, environment must be passed by hand, more code); `NSPopover`'s private `shouldHideAnchor` (private API).
- **Trade-offs:** the card can't extend past the window's edges. Context menus and WebKit's own extension popups stay macOS's (not ours to draw).

## 2026-11-29 — Per-tab volume with a page script (Claude)
- **What:** `MediaControls/TabVolume`: one user script in every frame (page world, document start) that sits idle
  until a tab is first set below 100%. Then it wraps `HTMLMediaElement.prototype.volume` (the page reads and sets its
  own value; the element plays at that × the tab's level), `play()` (to catch `new Audio()`), and
  `AudioNode.connect/disconnect` so anything sent to an `AudioDestinationNode` goes through one gain node per context.
  The main frame passes the level to its frames by `postMessage` (a frame only accepts it from its parent and hides it
  from the page's own listeners), and to frames that load later. `BrowserTab.volume` (0…1, kept across pages in the
  tab, not saved with the session, like mute) is re-applied on each commit and finish. UI: the speaker's right-click
  menu (presets), and a sound mixer popover (`Shell/PageTools/SoundMixer.swift`) from a speaker in the sidebar's
  bottom row / compact bar, shown while any tab plays, is muted or turned down; View ▸ Sound Mixer…. Part of the
  existing Audio feature; the script is removed when it's off.
- **Why:** public web API that a WebKit update won't remove, covers Web Audio and iframes, and pages never turned
  down are left alone.
- **Rejected:** `WKWebView._setMediaVolumeForTesting:` (testing-only SPI; media elements only). Routing media elements
  through `createMediaElementSource` to allow boosting above 100% (cross-origin media without CORS goes silent, which
  would break most video sites). Per-tab user content controllers (profiles share one; it would mean a controller per tab).
- **Known gaps:** Web Audio connected before the page's first change plays at full level until reload; media inside
  shadow DOM that autoplays without `play()` isn't found until it's played by script. No boost above 100%.

## 2026-11-29 — The mini player also follows Spotify's web player in a tab (Claude)
- **What:** `MiniPlayer/SpotifyWebBridge`: a script in Wisp's own content world (`wisp.miniPlayer`), main frame,
  document end, that exits unless the page is open.spotify.com. Once a second it reads `navigator.mediaSession`
  (title, artist, album, largest artwork) and the player bar (`data-testid` `playback-position`/`-duration`,
  `control-button-shuffle`/`-repeat` `aria-checked`) and posts only on a change or a position jump over 2.5 s.
  Controls `.click()` the bar's own buttons; scrubbing sets the progress `input[type=range]` and fires input/change.
  `SpotifyPlayer` keeps the app's and the web player's songs apart and shows whichever plays (both paused: the web
  one). The cover click brings that tab forward. A tab's page going away calls `forget(_:)`.
- **Why:** checking it live showed Spotify playing in a Wisp tab, not the app. In a browser, that's the common case,
  and it needs no permission at all.
- **Rejected:** WebKit's now-playing SPI (`_requestActiveNowPlayingSessionInfo`; private, no artwork, no controls).
  A MutationObserver (fires every second anyway as the position ticks; a 1 s timer that posts on change is simpler).
- **Fragile part:** the `data-testid` names are Spotify's. If they change, the song still shows from the media
  session and the buttons quietly do nothing; `SpotifyWebBridgeTests` pins the names we rely on.
- **Update, same day:** checked live, Spotify had already dropped `control-button-shuffle` (Smart Shuffle), and its
  shuffle is a plain button whose name says what the next press does ("Enable Smart Shuffle for Calm" while on). So
  shuffle and repeat are found by test ID, then any test ID naming them, then by place (just before skip back / just
  after skip forward); visible copies win; on/off comes from the name (English: off only for "Enable shuffle…" or
  "Enable repeat"), then aria-checked/aria-pressed, then Spotify's green. Rejected: color alone (theme-dependent) and
  aria-checked alone (Spotify's shuffle has none).

## 2026-11-29 — Spotify mini player through Spotify's broadcast and Apple Events (Claude)
- **What:** a new `Features/MiniPlayer` module (`SpotifyPlayer`, `SpotifyScripting`, `CoverLoader`, three looks) and
  pure logic in `BrowserCore/MiniPlayer` (`NowPlaying`, `SpotifyBroadcast`, `SpotifyArtwork`, `PlaybackTime`,
  `CoverPalette`, `MiniPlayerStyle`). What's playing comes from Spotify's distributed notification
  `com.spotify.client.PlaybackStateChanged` (no permission needed). Controls and the cover's address use raw Apple
  Events (`NSAppleEventDescriptor`, codes from Spotify's sdef) sent off the main thread with `.neverInteract`; the
  "control Spotify" prompt is only asked through `AEDeterminePermissionToAutomateTarget(asking: true)` when a control
  is pressed, never at launch. Without permission the cover comes from Spotify's public oEmbed page
  (`open.spotify.com/oembed`), fetched with an ephemeral session, shrunk to 320 px. The position counts on locally and
  is checked every 15 s only while playing and allowed. One shared player, made by AppController only while the
  feature is on (on by default, in Power tools). The app now has an entitlements file (`App/Wisp.entitlements`,
  `com.apple.security.automation.apple-events`, needed under the hardened runtime) and `NSAppleEventsUsageDescription`.
- **Why:** checking or skipping a song is frequent and tiny; a trip to another app breaks focus. The broadcast costs
  nothing and needs no prompt, so the player shows the song before asking for anything.
- **Rejected:** the Spotify Web API (needs an OAuth sign-in, a client ID and the network for every skip; works without
  the desktop app, but that's not the case to solve). `NSAppleScript` (loads the script compiler, main thread only).
  The system's MediaRemote "now playing" (private framework; AGENTS.md rules out private API without a fallback).
  Polling Spotify every second (wakes both apps for nothing; the broadcast plus a local clock is enough).
- **Looks:** Simple (row), Vinyl (record turns at 33⅓ rpm computed from the song's position, so it never jumps; the
  arm moves in over the song) and Aura (a 3×3 `MeshGradient` of four cover colors whose inner points drift on slow
  out-of-step waves, plus the wind lines). Animated views run in `TimelineView`s that pause when the song does or
  when motion is off / Reduce Motion is on.

## 2026-11-29 — Assistant answers laid out in blocks (Claude)
- **What:** `BrowserCore/Assistant/AnswerBlocks` splits an answer into headings, paragraphs, bullets (two depths),
  numbered items (keeping the model's numbers), quotes, code and dividers, and `inlineRuns` splits bold, italics and
  code inside a block. The panel draws them in `Shell/Assistant/AnswerView` (13 pt text, a muted dot or number in a
  hanging indent, a 2.5 pt bar for quotes, a soft monospaced box for code, more space above headings than below), each
  block a `BreezeText`; blocks that appear while the answer is being written sweep in, older ones don't replay.
  Reader's summary card uses the same blocks as HTML (`ReaderSummaryHTML`), every text escaped and set with
  `innerHTML` (the card was a `<p>`, now a `<div>`). Your own questions sit in a quieter gray bubble; finished
  answers get a quiet copy button underneath (always shown: hover didn't register over the selectable text in the
  panel's scroll view, with `onHover` or a tracking area).
- **Why:** answers shown as one run of text read as a wall, and the on-device model writes Markdown lists and
  headings most of the time. The parser is tolerant (an answer is parsed again on every streamed update): a short
  "Pros:" or "**Pros**" line counts as a heading, a half-open code fence is still code, years and prices aren't
  numbered items.
- **Rejected:** `AttributedString(markdown:)` with full syntax (SwiftUI `Text` ignores its block intents, so lists
  and headings still render flat); a `WKWebView` for answers (a web process per panel for a few lines of text).
- **Trade-off:** text selection stays within one block at a time; Copy takes the whole answer.

## 2026-11-29 — No title bar; quick settings behind the settings button (Claude)
- **What:** the strip above the page (page title, plus back/forward and the sidebar button when the sidebar was
  hidden or on the right) is gone; the page card now reaches the window's top with the same 8 pt margin as the other
  edges. The window buttons (close, minimize, zoom) show only where they have room: a left sidebar, a top tab bar or
  Focus's top row (`BrowserWindowModel.windowControlsHaveRoom`). Elsewhere `BrowserWindowController` hides them and
  `WindowControlsPeek` brings them back when the pointer reaches the top-left corner, on a small floating pill that
  also holds the sidebar button and back/forward while there's no sidebar showing them. The corner uses an AppKit
  tracking area in a view that returns nil from `hitTest` (`HoverZone`), so the page under it still gets clicks. A
  sidebar peeking in from the left shows the buttons too. Full screen always shows them (macOS keeps them in its
  slide-down menu bar). The settings button at the bottom of the sidebar (and now in the compact tab bar) opens
  quick settings (`QuickSettingsPanel`): Automatic/Light/Dark, Dark pages, Block ads and trackers, Lightweight Mode,
  Battery saver, the four tab layouts, and "More settings…" for the full page. ⌘, still opens Settings.
- **Why:** the user asked for the whole window for the page, and for a quick way to reach everyday settings. The
  title duplicated the sidebar's tab row. Quick settings holds what changes with the moment (a dark room, a site that
  breaks with blocking, a small screen, running on battery); what's set once stays in Settings.
- **Rejected:** moving the standard buttons into the right-hand sidebar by setting their frames (AppKit lays them
  out again on resize and full screen, so it fights the system); drawing our own traffic lights (they'd drift from
  macOS's look between versions); keeping them always visible over the page's corner (covers the page's own
  top-left controls).
- **Trade-offs:** the window can still be dragged by its margins, but there's less of it to grab. Double-clicking a
  title bar to zoom only works on the margins now.

## 2026-11-29 — No title bar; quick settings behind the settings button (Claude)
- **What:** the strip above the page (page title, plus back/forward and the sidebar button when the sidebar was
  hidden or on the right) is gone; the page card now reaches the window's top with the same 8 pt margin as the other
  edges. The window buttons (close, minimize, zoom) show only where they have room: a left sidebar, a top tab bar or
  Focus's top row (`BrowserWindowModel.windowControlsHaveRoom`). Elsewhere `BrowserWindowController` hides them and
  `WindowControlsPeek` brings them back when the pointer reaches the top-left corner, on a small floating pill that
  also holds the sidebar button and back/forward while there's no sidebar showing them. The corner uses an AppKit
  tracking area in a view that returns nil from `hitTest` (`HoverZone`), so the page under it still gets clicks. A
  sidebar peeking in from the left shows the buttons too. Full screen always shows them (macOS keeps them in its
  slide-down menu bar). The settings button at the bottom of the sidebar (and now in the compact tab bar) opens
  quick settings (`QuickSettingsPanel`): Automatic/Light/Dark, Dark pages, Block ads and trackers, Lightweight Mode,
  Battery saver, the four tab layouts, and "More settings…" for the full page. ⌘, still opens Settings.
- **Why:** the user asked for the whole window for the page, and for a quick way to reach everyday settings. The
  title duplicated the sidebar's tab row. Quick settings holds what changes with the moment (a dark room, a site that
  breaks with blocking, a small screen, running on battery); what's set once stays in Settings.
- **Rejected:** moving the standard buttons into the right-hand sidebar by setting their frames (AppKit lays them
  out again on resize and full screen, so it fights the system); drawing our own traffic lights (they'd drift from
  macOS's look between versions); keeping them always visible over the page's corner (covers the page's own
  top-left controls).
- **Trade-offs:** the window can still be dragged by its margins, but there's less of it to grab. Double-clicking a
  title bar to zoom only works on the margins now.

## 2026-11-29 — The assistant's text breezes in (Claude)
- **What:** `DesignSystem/Brand/BreezeText` replaces `Text` wherever the assistant writes: chat answers and summaries in
  the panel, tab names (sidebar and compact bar, only while the tab has a custom name, so ordinary page titles just
  change), download names, Tidy Tabs group names and Compare Tabs cells (staggered). A soft front moves left to right
  through the glyphs (`BreezeRenderer`, a SwiftUI `TextRenderer`, macOS 15+); within 16 glyphs of it each one fades
  in, drifts 7 pt from the left, sways a little and un-blurs. Streaming answers carry on from where the front is, so
  only new words sweep in; speed follows the motion preset and speeds up when far behind so text never waits. Lines
  already settled are drawn whole, and the timeline stops once the sweep is done. Reader's summary card is HTML, so it
  gets the same look per word with a CSS keyframe (`ReaderPage.summaryScript(animated:)`).
- **Why:** the user wanted assistant output to "appear with the wind, without the wind": the brand's motion, not its
  wind lines. Per-glyph drift and blur reads as air without drawing any.
- **Motion:** off shows text at once; Reduce Motion keeps the fade only (no drift or blur); Reader also honors
  `prefers-reduced-motion`.
- **Rejected:** a typewriter effect (reads as a terminal, not as wind); animating opacity of whole messages (no sense
  of direction); `contentTransition(.interpolate)` (morphs text, can't stagger).

## 2026-11-29 — Everyday tools: memory budget, battery saver, page watch, compare, site limits, presets, privacy card, Handoff (Claude)
- **What:** eight features picked by the user from a brainstorm of reasons to download Wisp. Each costs nothing while
  it's off or unused, keeps its logic in BrowserCore (tested in `EverydayToolsTests`), and adds no dependency.
- **Memory budget** (`MemoryBudget`, `MemoryBudgetPolicy`, `TabSleepCoordinator.runBudgetPass`, `PerformanceState`,
  sidebar `MemoryGauge`). Off by default. While set, the 60 s tab sleep loop samples Wisp plus its WebKit processes
  with the same Darwin calls as Activity Monitor (off the main thread), and over budget sleeps the oldest eligible
  background tabs until the total is under 85 % of the budget (hysteresis, so it doesn't sleep a tab every minute).
  Per-tab footprints come from the guarded web process ID; tabs without one count at the average. Background tabs
  also drop their Back/Forward cache. Choices stop at half the Mac's RAM. *Rejected:* archiving tabs to meet the
  budget (closing tabs is auto-archive's job, by age, and losing a tab to a number felt wrong); a budget on by default
  (tab sleep's awake budget already covers most people).
- **Battery saver** (`BatterySaverPolicy`, `BatterySavings`, `SystemMonitor` power source via IOKit's
  `IOPSNotificationCreateRunLoopSource`, `WebEngine/AutoplayHold`). On by default, only acts on battery: the idle
  timeout drops to at most 5 minutes (tab sleep Never stays never), every background tab drops its cached pages, and
  autoplay is held until the page has had a click (WebKit's `mediaTypesRequiringUserActionForPlayback = .all` for new
  web views, plus a page-world script for pages loaded later, since the configuration is fixed per web view).
  *Battery saved* is an estimate and says so: tab-minutes asleep that wouldn't have been (credited when a tab is put
  to sleep early, up to the user's own timeout, at most an hour) × 0.3 W per awake background tab ÷ 6 W for a MacBook
  browsing. *Rejected:* measuring real energy (no public per-process energy API for WebKit helpers); freezing pages
  with private WebKit API.
- **Page watch** (`PageWatch`, `PageWatchSchedule`, `PageWatchesFile`; `WebEngine/PageWatchScript` and
  `PageWatchChecker`; `Shell/PowerTools/PageWatchStore`). New feature switch `.pageWatch` (power tools). Picking
  reuses zap's selector logic in its own content world. Checks run hourly (daily once a watch can't find its element
  3 times) in a hidden web view on the regular profile (so sign-ins and Shields apply) that's thrown away after each
  check; at most 20 watches, one check at a time. Notifications through `UNUserNotificationCenter`, asked for on the
  first watch; clicking one opens the page. *Rejected:* keeping the tab alive (the point is no open tab); a server.
  Checks only run while Wisp is open (said in Settings' footer copy implicitly: "Wisp checks it").
- **Compare tabs** (`ComparisonTable`, `AssistantPrompts.compareInstructions/comparePrompt`, new `AssistantTool.compareTabs`
  (off / when I ask), `Features/Assistant/TabComparer`, `CompareTabsSheet`). The on-device model gets each page's title
  and the start of its text (an even share of ~6000 characters, to fit its context) and fills a `@Generable` list of
  rows; `ComparisonTable.make` pads, trims, dedupes and drops rows no page answers. Sleeping tabs can't be read (we
  don't wake them behind your back); the sheet marks them.
- **Daily site limits** (`SiteTimeLimit`, `SiteTimeLedger`, `Shell/PowerTools/SiteTimeTracker`, `TimeUpOverlay`). Part of
  Focus (no new switch). A 15 s tick, only while a limit is set, counts time when Wisp is active and the key window's
  selected page is a limited site; counts are per day, limited sites only, in UserDefaults. When time runs out the
  page's background sweeps over it behind the intro's misty front (`IntroRevealMask`, reused), then the tab reloads into
  the block page. `FocusBlocking.check` now returns a `FocusBlock` (icon, title, message, link) so focus and limits
  share one page; "Five more minutes" adds 5 minutes for today. With motion off it just reloads.
- **Calm presets** (`BoostPreset`): curated hide-lists applied as ordinary boosts (CSS only, so a stale selector hides
  nothing rather than breaking a page). Shown in the boost panel for the site and as a gallery in Settings ▸ Power
  tools. Preset parts are listed under their preset, not among hand-zapped parts. The selectors were written from the
  sites' current markup and are not verified against live pages yet (see HANDOFF).
- **Weekly privacy card** (`ShieldsStats.days`, `PrivacyWeek`, `PrivacyCardView`/`PrivacyCardSheet`). Shields stats now
  keep blocked counts per day for 28 days. Estimates: 25 KB and 20 ms per blocked request (low on purpose: requests
  overlap). The card shows counts and the most-blocked tracker sites only, never pages visited. Rendered with
  `ImageRenderer` at 2×; Copy, Save and the system share sheet (`ShareLink`).
- **Handoff** (`BrowserWindowController.observeHandoff`): the system's `NSUserActivityTypeBrowsingWeb` with the selected
  http(s) page, set as the window's user activity, so it opens in the iPhone's default browser. Not in private windows;
  `BrowserSettings.handoff` turns it off. No search or public indexing. *Rejected:* an iCloud or server-based "send tab".

## 2026-11-29 — Calm chrome: the page is the loudest thing (Claude)
- **What:** at the user's request ("elegant and minimalistic, so it feels good to use"), one pass over the chrome
  with a single rule: the chrome recedes until you reach for it.
  - Toolbar icons rest at 55% and firm up under the pointer, with a fainter hover.
  - The selected tab is a solid pill (white card with a hairline and whisper shadow in light mode, a faint
    fill in dark), with no tinted wash.
  - Tab and New Tab rows are 32 pt with 8 pt corners; a tab shows its ✕ only on hover. Pinned tabs sit above a
    hairline instead of a "Pinned" heading.
  - The address bar is fainter, regular weight, with no lock on secure pages (a crossed lock only when a page
    isn't HTTPS).
  - The Space header is smaller and gray; the current Space is a faint circle (it was a bright white disc).
  - Page and app page cards have a softer, wider shadow; the loading bar is 2 pt.
  - The start page drops its wind lines and glow for a faint gradient, a thin clock, a lighter search pill and
    calmer site tiles. The command bar's shadow is lighter.
- **Rejected:** wider sidebar padding (it would move the sidebar button off the spot it shares with the top
  strip); hiding back, forward and reload until hover (too hidden for everyday controls).

## 2026-11-29 — Wisp's own colors are black and white (Claude)
- **What:** at the user's request the default look (the Breeze theme, shown as "Black & white") and the brand
  palette are black and white, like the icon, instead of lagoon teal into sky blue. Light mode: white into soft
  gray; dark mode: near-black. The mark's badge is a black circle with a faint rim. Setup's drifting fields are
  grays. Spaces saved as Breeze (the raw value is still `breeze`) turn black and white too.
- **Accent:** near-black in light mode, graphite gray (#8F8F8F) in dark mode, not white: macOS draws white
  labels on accented buttons and a white knob on accented switches, which would vanish on white. The welcome
  screen's main button uses `WispPrimaryButtonStyle` (a true white-on-black / black-on-white capsule) instead.
- **Rejected:** a new "Mono" Space color next to Breeze (the user asked for the default to change, and two
  "Wisp" looks is one too many); white accent in dark mode (unreadable controls).

## 2026-11-29 — A see-through wind intro on first launch (Claude)
- **What:** at the user's request (Arc-like, then "on their current screen and transparent", with "wispy,
  realistic wind, not dots"), the very first launch opens a clear, borderless window at screen-saver level over
  the screen with the pointer (`Shell/Onboarding/IntroOverlay.swift`). Nothing goes dark: nine gusts of wind
  drift across the desktop, each a soft band of 26–44 fine, faint strands that weave around its middle and fray
  apart toward the tail, over a faint haze, blended additively (`plusLighter`) so crossings look like thicker
  mist. No bright heads. Then five gusts run across the welcome window's spot and the window is blown in behind a
  ragged, misty front with strands reaching ahead of it. About 4.3 seconds.
- **How the window forms:** the real welcome window is on screen from the start with a clear background, no
  shadow and hidden traffic lights, its SwiftUI content masked by `IntroRevealMask` (everything behind a ragged
  front, blurred 30 pt, plus thin wisps). The overlay's forming gusts compute their heads from the same
  `IntroRevealMask.front`, and both run off the same start time (`OnboardingModel.introStart`), so they stay
  together. When the front has passed, the window gets its background, shadow and buttons back and the mask
  goes away. Frames are pure functions of time (`TimelineView` + `Canvas`) with fixed pseudo-random gusts.
- **Rules:** first launch only (never for setup from Settings); only when big movement is allowed (motion on,
  Reduce Motion off), otherwise the welcome window as before; any click or key fades the wind in 0.35 s and shows
  the window at once; everything is released at the end. The `WispSkipIntro` default turns it off. Fixed timing,
  not the motion presets: it's a short film, not UI feedback.
- **Rejected:** darkening the screen (the user wanted it over their own desktop); glowing streak heads (read as
  dots); hard horizontal bands for the reveal (looked like a wipe, and showed lines); a snapshot of the welcome
  window (materials don't snapshot well); a video file (download size).

## 2026-11-29 — Settings, History, Activity Monitor, Archived tabs and About open inside the browser window (Claude)
- **What:** at the user's request these are no longer separate windows (or, for Archived tabs, a sheet). They open
  as an `AppPage` in the window's page card, in place of the web page, with the sidebar still beside them. A round
  ✕, Escape (unless you're typing in a field or recording a shortcut), ⌘W, picking any tab, switching Space or
  going to an address closes the page. ⌘, / the sidebar gear / menus open it in the window you're using (a new
  one if there's none); the gear toggles Settings. "Manage extensions…" and "Shields settings…" now land on their
  section. Settings is a quiet section list with its own search (no window toolbar to hold `.searchable`), plain
  monochrome icons instead of colored tiles, and no gray behind grouped sections.
- **Why:** separate windows looked bolted on and piled up behind the browser; the page card is where everything
  else in Wisp happens. The web page under the app page stays loaded (hidden, no focus), so closing is instant.
- **Kept separate on purpose:** setup (it runs before there's a browser window, and is a full-window moment), mini
  windows (links from other apps), the screenshot editor (Features can't import Shell), and small sheets/popovers
  that are already in the window (Space editor, Tidy tabs, Web app, Downloads, Shields).
- **Rejected:** Settings as a tab with an internal `wisp://` URL (would touch session saving, menus, the command bar,
  history and every "url == nil means start page" check), and a sheet (modal, and still a box on top of the app).

## 2026-11-29 — Lighter tabs: light sleep, page checks on view, dark mode's engine only when dark (Claude)
- **What:** the user asked for single tabs to use less memory. Four changes, no feature removed:
  1. **Light sleep.** A background tab out of view for 2 minutes drops the earlier pages WebKit keeps for
     instant Back/Forward (`TabSleepPolicy.tabsToTrim`, `TabWebController.dropCachedPages`). With a memory
     warning every background tab does it at once; when memory is critical the tabs in view do too, and WebKit's
     spare page processes are ended. It runs on the existing once-a-minute tab-sleep pass, even with tab sleep set
     to Never (the page itself keeps running). Why: a tab that has visited a few sites keeps whole extra pages,
     cross-site ones often in a suspended WebContent process of their own, which the benchmark never saw (it
     never navigates within a tab). Cost: Back in such a tab reloads instead of being instant.
  2. **Reader and Translate checks run when a tab is shown,** not when a background page finishes loading
     (`pendingPageChecks`, `pageToolsTabShown`). A ⌘-clicked tab no longer gets two extra script worlds (and the
     language model) until you look at it.
  3. **Dark mode's 360 KB engine is only injected while it's in effect:** On, or "When my Mac is in dark mode"
     while Wisp looks dark. Wisp watches its appearance in that mode; turning dark gives open pages the engine.
  4. **A closed or sleeping tab's Reader article and summary are let go** (they stayed until the window closed).
- **Private API:** `-[WKWebView _clearBackForwardCache]` and `-[WKProcessPool _clearWebProcessCache]`, each behind
  `responds(to:)` in `WebEngine/WebViewMemory.swift`; without them light sleep does nothing and tabs work as before.
- **Rejected:** turning the back/forward cache off (`_setUsesPageCache:`; Back would always reload, even in the
  tab you're using), sharing processes between same-site tabs (weaker isolation, one crash takes several tabs),
  not loading ⌘-clicked tabs until shown (people expect them ready), merging Wisp's script worlds (passwords keep
  their own world on purpose; see "Passwords"), `inactiveSchedulingPolicy` (WebKit's default already throttles).

## 2026-11-29 — App icon: a breeze on black (Claude)
- **What:** at the user's request the icon is a soft, airy breeze on a near-black fill (#16191D → black): three
  gusts of white air like the original wind mark (top and middle curl up, bottom curls down) with a white aura,
  filling most of the icon. It replaced, the same day, a single smoke wisp that looped (the user found it small,
  string-like and not like the original). The in-app mark (`WispGlyph`) is now the same three gusts as plain strokes.
- **How:** `Tools/make-icon.swift` renders it (CoreGraphics + Core Image): each gust is a band of ~1000 wide,
  faint fibers (most near the middle) that drift and turn a little, fade in from the tail and narrow into the
  curl; then two blurs and a two-layer white glow. Seeded random numbers make it reproducible. It's one non-glass
  PNG layer (`wisp.png`, 1024 px) in the Icon Composer document, with no shadow or translucency, so Liquid Glass
  keeps it soft; Xcode still makes the flat `AppIcon.icns` for macOS 15. Run it compiled (`swiftc -O`).
- **Rejected:** thin twisting filaments (read as string), one stroke (the user wanted the original's several
  swoops), SVG layers (soft air needs thousands of translucent, blurred strokes, a raster job), glass on the
  layer (a specular edge on something that should look soft), a colored glow (the user asked for white).

## 2026-11-29 — Polish pass: airy default, start page, sidebar peek, own icons, animated setup, speed (Claude)
- **Airy white default.** `WispTheme.standard` (Breeze) is now near-white at the top fading to a pale sky, with its own
  dark-mode pair (`darkTop`/`darkBottom`) and a `strength` for how much of the theme shows through the window
  (`isAiry`). Other Space colors keep their old look. The selected tab is a `WispSelectionPill` (near-solid white plus
  the breeze wash and a hairline on airy themes, so it still shows on white). Swatches use `theme.swatch` so the
  airy theme isn't a white dot in pickers. Rejected: pure white, which would merge the window with the white page card.
- **Address pill shows at most 3 buttons** (`AddressPillButtons`, limit 3). Priority: Shields, the extensions menu
  (when any are installed), Translate/Reader (whichever is active first), then pinned extensions in the room left.
  Why: with 4+ the URL got squeezed to nothing. Everything still reachable: the extensions menu lists all of them,
  and Reader/Translate are in the View menu.
- **Sidebar peek.** With the sidebar hidden, an 8 pt strip on its edge (`SidebarPeek`) slides the sidebar in as a
  floating card; it slides out 350 ms after the pointer leaves, and stays while a menu, popover, drag or the Space
  editor is open. The toggle sits right after the traffic lights (or at the outer edge for a right-hand sidebar) in
  the same spot whether the sidebar is shown or not (`SidebarMetrics`). While a right-hand sidebar is shown, the top strip hides its own
  back/forward/toggle, because the sidebar already has them. Rejected: a wider hot zone, which would
  cover the page's own scrollbar and edge.
- **Wisp's own icons (`WispIcon`, DesignSystem/Brand).** Toolbar and sidebar glyphs (sidebar, back, forward, reload,
  stop, new tab, settings, overview, downloads, shields) and 16 Space icons are `Shape`s drawn on a unit square, with
  the brand's round caps and the gust's curve. `IconButton` takes a `WispIcon`. Space icons are stored as `"wisp.x"`
  names; old SF Symbol names map to the matching Wisp icon (house → home, star → spark; `WispIcon(spaceName:)`) or still draw as symbols (`SpaceIconView`), and menus, which can only show SF Symbols, map Wisp names to
  the closest symbol (`SpaceIconView.menuSymbol`). Settings sections get System Settings-style colored tiles
  (`SettingsPaneTile`), using Wisp icons where one fits. Rejected: a bundled icon font or asset catalog of PDFs
  (size, and they can't follow stroke weight).
- **Start page** (`Shell/StartPage`): the time, a greeting and date, a search pill, and up to 8 tiles: favorites first,
  then the most visited sites of the last 90 days (`LibraryDatabase.topSites`, one grouped query on the last-visit
  index; ranking and naming in `BrowserCore/StartPage`, with tests). Tiles are tinted with their favicon's color
  (`FaviconTint`, a 12 × 12 average, cached per host). The new-tab command bar sits inside the start page in the
  pill's spot (`commandBarIsInline`), undimmed, so tiles stay visible and clickable; over a real page it still
  floats as before. Private windows show favorites only and say they're private. No web view, ~0 cost when not
  shown; the clock redraws once a minute. Rejected: a web page (a WebContent process for every new tab), Safari-style
  sections (reading list, suggestions: more than people use).
- **Animated setup** (`OnboardingAtmosphere`): drifting radial color fields and gusts streaming along the wind lines
  in one `Canvas`, only while setup is open; the welcome screen plays a short intro (a gust sweeps, the mark blows in
  with a ripple, the title arrives letter by letter, then the buttons); steps change with a blur, scale and slide.
  It uses a new `MotionPreset.expressive` spring via `withExpressiveMotion` (brand moments only) and
  `allowsAmbientMotion`: with motion Off or Reduce Motion the backdrop is one still frame and the intro is skipped.
  Lightweight Mode only caps it at 30 fps: it's about glass, blur and shadows, and the user (who has it on) asked for
  the animation; motion has its own setting. Rejected: Metal shaders (`.colorEffect` needs macOS 14+ and is fine, but radial gradients look
  the same here and cost less), a video (download size).
- **Speed (from a read-only audit; no feature removed):**
  - Sidebar rows and compact tab chips are their own views (`SidebarTabItem`, `CompactChipItem`), and back/forward/
    reload are `NavButtons`, so a tab switch or a page's loading state no longer re-applies every row's drag/drop
    closures. The page card no longer redraws on every progress tick (`LoadingBar` reads progress itself).
  - `SettingsStore.shortcuts` is stored and rebuilt only when shortcuts change (it was built on every tooltip).
  - Session saves: snapshot on main, JSON encode + write on a serial utility queue; synchronous at quit.
  - Command-bar rows are remembered per (text, mode, history, suggestions, bookmark count, opening), so hover, arrow
    keys, submit and pre-render don't rebuild them. A background tab renamed while the bar is open shows its new
    title at the next keystroke.
  - Translation stops polling while its page isn't visible (the caller passes `isVisible`); the language sample walks
    text nodes up to the limit instead of `innerText` (no full-page layout copy) and the recognizer runs off main.
  - Favicons: misses are remembered (no disk hit per redraw), restored tabs take icons from memory and fill the rest
    just after the first frame. Overview thumbnails decode at 720 px. The search-suggestion service is lazy.
  - Not done (behavior or risk): a `LazyVStack` for the tab list (could break the selection slide and drop targets),
    deferring page checks for background tabs (Reader/Translate buttons would appear late), a lowercase bookmark
    index (worth it only with thousands of bookmarks; next step if command-bar typing is slow with an import).

## 2026-11-29 — Brand: "Breeze" (Claude)
- **What:** Wisp's identity is "Breeze" (picked by the user from three directions: Lantern, Breeze, Cirrus).
  - **Mark:** one gust that loops once with a thinner trail under it. It's a `Shape` (`WispGlyph`), so it draws
    at any size with no image asset, and can draw itself in on the welcome screen (through `withMotion`).
  - **Icon:** an Icon Composer document (`App/Resources/AppIcon.icon`, written by `Tools/make-icon.swift`: two
    SVG glass layers on a lagoon → sky gradient, with a dark variant). Xcode makes the Liquid Glass icon for
    macOS 26+ and a flat `AppIcon.icns` for macOS 15 from it. The old `AppIcon.appiconset` is gone.
    Rejected: hand-drawn PNG sizes in an appiconset (no dark/tinted/clear icons, and macOS 26 may put it in a
    gray "legacy" frame). XcodeGen 2.49 adds `.icon` as `wrapper.icon` with no extra config.
  - **Type:** SF Pro Expanded (bold/semibold, `Font.wispDisplay` / `wispTitle`) for brand headings, SF Pro
    Rounded (`wispTagline`) for the line under them; dense UI keeps the system font. **No bundled font**: the
    width variant ships with macOS, so it costs no download size or memory. Rejected: New York (fit Lantern,
    not Breeze), a bundled display face (license and size for little gain).
  - **Palette (`WispPalette`):** lagoon #2FD3C6, sky #1677D9 (also the app's AccentColor), deep #0B2A3F, mist
    #EFFBFA. `SpaceColor.breeze` is new, first, and the default for new Spaces and `Space.home`; existing Spaces
    keep their saved color (lavender keeps its old values). With the user's OK their Home Space was switched
    to Breeze.
  - **Motif:** faint wind lines (`WispStreamlines`), one static vector path, on the welcome/setup backdrop, the
    new-tab backdrop, About and empty states. It never animates, so it costs nothing on screen. The selected
    tab (sidebar and compact tab bar) gets a "breeze wash" (`WispBreezeWash`, a leading-edge tint of the Space's accent that fades out).
    Rejected: a small swash stroke under the selected tab (tried in the app: at 18 pt it read as a stray
    underline).
  - **Where:** welcome (mark drawing in, expanded title), setup headings and an accent progress dot, new-tab
    wordmark, a branded About window (replacing the standard panel, which can't use the brand type), a header
    on every Settings pane (symbol on a gradient tile, expanded title; the duplicate toolbar title is removed),
    and `WispEmptyState` for empty History, archived tabs and the locked Passwords pane. Searches that find
    nothing keep `ContentUnavailableView`.
- **Lightweight Mode / Reduce Motion / appearance:** nothing new uses glass, blur or shadows except through
  `.wispSurface`/`.wispShadow`; the only animation is the welcome mark's draw-in via `withMotion` (instant when
  motion is off). Brand text uses `WispPalette.ink` (deep in light, near-white in dark).

## 2026-11-29 — Assistant modes: off, when I ask, automatically (Claude)
- **What:** each assistant feature (`AssistantTool`) has its own `AssistantMode`, under the Assistant switch,
  which stays the master off (`BrowserSettings.assistantMode` returns `.off` while it's off). Defaults keep
  batch 4's behavior: everything on request, except the command bar's Ask row for question-like text.
- **What "automatically" means** (chosen with the user):
  - Tab names: every new tab with a long title (or "Title - Site") gets a short name when its page loads; the
    full title shows on hover. This needed tab names in general, so Rename Tab… came with it.
  - Page summaries: a card at the top of Reader, not for every page (cost and battery).
  - Tidy tabs: offer at 15 regular tabs, then every 10 more; never move tabs on its own.
  - Download names: rename right away, with Undo in the list.
  - Questions about a page can't be automatic (there's nothing to ask), and command-bar "when I ask" means a
    leading "?".
- **Why it's shaped like this:** a typed name always wins over an automatic one (`rename(to:automatic:)`), and
  "Rename with Assistant" counts as the user's choice, so asking for a name and then navigating keeps it.
  Automatic names are re-checked on each page load rather than cleared on commit, so waking a sleeping tab
  doesn't flash the long title. `TabNameQueue` serializes model calls (restoring a session wakes many pages)
  and caches by title. Reader stays assistant-free: the app passes a `ReaderSummary` in, and the card is set
  with `textContent` from a JSON string, so model output can't become HTML.
- **Rejected:** a single "assistant automation" switch (the user asked for per-feature control); summarizing
  every article automatically; sorting tabs without asking; a separate "suggest names" mode for downloads
  (the sparkle button already covers "when I ask").
- **After the in-app check:** the on-device model's names need guard rails, because automatic means nobody
  reviews them first. Tab names keep the title's capitalization, reject a cut-off title ("HTTP - Wiki"), and
  fall back to the title minus the site's name when the answer isn't usable; that's a plain rule, not a model
  call. Download names are only asked for when there's a page title, because with just a hex name and an
  address the model echoed its instructions ("Short description of the text"). Re-checking tab names on title
  changes (not only on "finished") covers back/forward pages and web apps; remembered titles make it free.

## 2026-11-29 — System tools: phase 7, batch 4 (Claude)
Choices made with the user: keep the downloads list; per-tab Activity Monitor with a safe fallback; all four
assistant features (summarize, ask about the page, ask from the command bar, tidy tabs and download names);
shortcut presets plus rebinding any menu command.
- **Shortcuts are data in BrowserCore** (`KeyShortcut`, `ShortcutAction`, `ShortcutPreset`, `ShortcutMap`). The
  menu bar is still built once; `MainMenu.applyShortcuts` puts the keys on the `bound` items whenever settings
  change. The user's changes are stored as overrides on top of the preset, so switching presets keeps them; a
  preset key the user gave to another command is dropped, so a key never does two things. Taking a key from
  another command removes it there and says so (macOS-style), instead of refusing. Editing basics, Quit,
  ⌘1–9 and ⌃1–9 stay fixed (`ShortcutMap.reservedName`), and a shortcut needs ⌘ or ⌃ (or an F key) so typing
  in pages never triggers it. Presets differ only where the browsers really differ (sidebar, tab and Space
  arrows, hard reload, downloads, Control-Tab). Tooltips and hints read the map instead of hard-coding keys.
  Rejected: separate menu bars per preset (more code, and rebinding needs the map anyway); `NSUserKeyEquivalents`
  (per-title, breaks when titles change, like "Show Reader" ↔ "Hide Reader").
  The recorder catches keys with a local `NSEvent` key monitor that exists only while it's recording; overriding
  `performKeyEquivalent` alone let the menu bar take ⌘T first (found in the in-app check).
- **Downloads list: `downloads.json` (`DownloadsFile`)**, written 0.5 s after a download ends or the list changes,
  and at quit. Default: entries leave after a month (Settings ▸ General; "When Wisp quits" keeps the old
  behavior). **Private downloads are never written**; whether a download is private is read when the web view
  hands it over (`DownloadManager.adopt`), because a tab that only produced a download closes itself before
  the destination is chosen. They leave the list when the last private window closes. Retry downloads again
  through a web view of a window with the same privacy. Rejected: keeping downloads in the history database
  (they'd be cleared together, and the history DB isn't open for private windows).
- **Activity Monitor uses two private calls, both guarded.** (1) `-[WKWebView _webProcessIdentifier]`, behind
  `responds(to:)` (`WKWebView.wispWebProcessID`), gives each tab's WebContent process. Without it the window
  shows totals and a note. (2) `responsibility_get_pid_responsible_for_pid` from libSystem, looked up with
  `dlsym`, tells Wisp's own WebKit helpers (networking, GPU, extension pages) apart from Safari's and Mail's
  (`ProcessSampler.helpers`). Without it only the tabs' own processes are counted. Memory is
  `ri_phys_footprint` (the same number as Activity Monitor) and CPU comes from rusage time deltas, sampled every
  2 s off the main thread, only while the window is open. Tabs that share a process say so. Rejected: per-tab
  numbers from `WKWebView` memory APIs (none public); counting every WebKit process on the Mac (includes other
  apps).
- **The assistant is a feature module (`Features/Assistant`) and the first opt-in feature**
  (`BrowserFeature.isOptIn`, stored in `enabledOptInFeatures`, so it stays off for everyone until chosen).
  It uses only `SystemLanguageModel.default` (on device), never Private Cloud Compute. FoundationModels is
  macOS 26+ and Swift weak-links it automatically (checked: `LC_LOAD_WEAK_DYLIB`), so Wisp still opens on
  macOS 15.4; every call is behind `#available(macOS 26, *)`. Availability is only asked while the feature is
  on. Chats live in memory, one per window, and aren't saved. Page text is read in its own content world
  (`PageReader`, article/main first), capped at 9,000 characters per prompt; longer pages are summarized in up
  to 4 parts, then combined. Tidy Tabs and download names use guided generation (`@Generable`), and their
  output is cleaned by `TidyPlan` and `DownloadNaming` so a bad answer can't move the wrong tabs or write a
  path. Tidy only sees titles and sites, download names only the file name, page title and site. Tidy Tabs sorts tabs so each group sits together (since 2026-11-30, into a
  folder per group; see "Tidy Tabs sorts into folders"), can move a group to a new Space named by
  the model, and archives tabs that look finished, all only after you choose. Download names are suggested
  on request (a sparkle button on files named like "f8a7c9e2.pdf"), never automatically. Command-bar questions
  get an "Ask Assistant" row for "?…" or text that reads as a question (`AskDetection`). Rejected: a cloud
  model (privacy, and the brief said on-device only); summarizing every page on load (cost and battery).

## 2026-11-29 — Fixes from the batch 3 in-app check (Claude)
- **Extension window frames fall back to the window's current values** (`ExtensionWindowFrame`, BrowserCore).
  WebKit passes NaN for every frame value a `chrome.windows.create`/`update` call leaves out, and
  `NSWindow.setFrame` throws on NaN, which aborted Wisp (Vimium's "W" did it). A zero width or height
  counts as left out too, and the size never goes below 200×150. Rejected: only checking `isNull`/`isEmpty`
  (what crashed; NaN passes both) and ignoring the frame entirely (extensions that size popups need it).
- **`chrome.windows.create({tabId})` moves the tab with its live page** (`handOff`/`adopt` on the window
  model), like Chrome. The page keeps its web view when the new window's Space uses the same website data;
  otherwise it reloads there from its saved history and scroll. Private and regular windows never swap tabs.
  Extensions see a close in the old window and an open in the new one (same tab id) rather than
  `didMoveTab`, because each tab adapter belongs to one window. Rejected: ignoring `configuration.tabs` (the
  tab stayed put and the window opened empty).
- **Web apps clear the quarantine flag on the copy Wisp makes.** Wisp's Info.plist sets
  `LSFileQuarantineEnabled` (for downloads), so every file it writes is quarantined, including web apps
  built from its own embedded runner. Gatekeeper then refuses the ad-hoc-signed app or runs it from a
  read-only translocated copy. The copy comes from Wisp's own bundle, never the web, so after signing the
  installer removes `com.apple.quarantine` from every file in it. Rejected: turning off
  `LSFileQuarantineEnabled` (downloads must stay quarantined); writing the app with a helper process.
- **The installer creates `Contents/Resources`** before writing the icon; the runner has no resources of
  its own, so every web app with an icon failed with "Couldn't write the app".

## 2026-11-29 — Power tools: phase 7, batch 3 (Claude)
- **Bangs: a built-in set of 77 plus your own; unknown bangs are plain searches** (the user's choice). Nothing
  is sent to DuckDuckGo and no list is downloaded. A bang works at the start, middle or end of the text
  ("cats !yt"); the first known one wins. Yours override built-ins with the same trigger. Rejected: forwarding
  unknown bangs to DuckDuckGo (privacy), downloading DuckDuckGo's ~13,000 (size, licensing unclear).
- **Boosts: hide, font, width, colors and custom CSS; no custom JavaScript** (the user's choice, so a boost
  can't read a page's data). One user script carries every site's CSS as JSON and applies the most specific
  match at document start, in its own content world; it isn't installed while there are no boosts. Zap
  (click to hide) is a one-pick `callAsyncJavaScript` promise that Swift loops on, so there's no message
  handler to expose. Selectors are generated in the page (id, else classes and :nth-of-type up to a unique
  path) and rejected if they could break out of a CSS rule. Stored in `boosts.json`, not settings (CSS can be
  long).
- **Focus mode = page-only windows + optional blocking of a site list for a timed session.** Not asked; this is
  the common meaning (Arc/Safari focus features). Blocking lives in `WebEngine/FocusBlocking`, a static hook
  every tab checks before a main-frame load; blocked pages are a simulated page with a one-time "Open anyway"
  token, like the HTTPS-only warning. The session is app-wide and not saved across launches.
- **Web apps are real Dock apps** (the user's choice): Wisp copies a small runner app
  (`WebAppRunner`, built from `WebAppRuntime`, embedded in Contents/Helpers) to ~/Applications/Wisp Apps, writes
  the site, name and icon into the copy and signs it ad hoc again (`codesign --force --sign -`; editing
  Info.plist breaks the signature and unsigned code can't run on Apple silicon). Each app has its own bundle id
  (`com.wisp.webapp.<id>`), so WebKit gives it its own cookies and storage: you sign in once in the app.
  Rejected: copying Wisp's own executable (10–17 MB each, and Debug builds split it into a dylib), a shell-script
  launcher (the Dock would show Wisp, not the app), and app windows inside Wisp (the user wanted Dock apps).
  Removing an app trashes it and deletes its ~/Library data. Not yet in web apps: Shields, passwords,
  extensions, web notifications.
- **Clipboard history is opt-in, memory only, and only reads while Wisp is active** (the user chose to have it;
  off by default is ours). Copies made in other apps are never read (the change count is re-baselined on
  activation), nor anything copied while a private window is in front. Items marked concealed/transient
  (nspasteboard.org), and text that looks like a one-time code or password, are skipped. Rejected: saving it to
  disk (a browser shouldn't keep a copy of everything you copied).
- **Notes are plain JSON (`notes.json`, 0600), not encrypted**, like history. Private windows get no notes or
  boosts panel.
- **New Settings pane "Power tools" and a setup step**, so Features stays about page tools. Custom bangs are
  edited in Settings ▸ Search, next to the search engine.

## 2026-11-29 — Built-in passwords: phase 7, batch 2 (Claude)
- **One encrypted file, not Keychain items per login** (the user's choice). `Passwords.vault` in Application
  Support holds every login as JSON sealed with AES-GCM (CryptoKit); a "WISPPW1" + format byte header comes first.
  The 256-bit key is one generic-password item in the login Keychain (service "Wisp Passwords"), so a copy of the
  file alone (a backup, a synced folder) can't be read. Writes are atomic, 0600, one at a time on a serial queue,
  and flushed when quitting. Rejected: a Keychain internet-password item per login (the plan's first idea) —
  hundreds of Keychain calls to list or search, no place for notes, codes or "never save" sites, and every
  ad-hoc rebuild re-prompts per item. With ad-hoc signing, macOS asks once for the key after each rebuild.
- **Touch ID is an app-level check, asked on every fill** (the user's choice), plus unlocking Settings ▸
  Passwords and exporting. `LAContext` `.deviceOwnerAuthentication`, so Macs without Touch ID use the login
  password. It's a gate in Wisp, not Keychain access control: Keychain biometric ACLs need a provisioning
  profile and the data-protection keychain, which ad-hoc builds can't use. Revisit with Developer ID signing.
- **CryptoKit in BrowserCore**, only for the HMAC in verification codes (`OneTimeCode`, RFC 6238). It's on iOS
  too, so the core stays shareable.
- **Autofill script in its own content world** ("wisp.passwords"), main frame only. The site always comes from
  the message's frame security origin, never from the page. Fills use the native value setter plus input and
  change events so React/Vue forms notice. Only https pages (and http on localhost) fill (`LoginSite.canFill`);
  logins also fill on the same site's other hosts (accounts.example.com for example.com). Private windows fill
  but never offer to save.
- **The suggestions menu is a non-activating child panel**, so the page's field keeps focus and typing still
  goes to the page. While it's open the page script forwards arrow keys, Return and Escape. Rejected: an
  `NSMenu` (takes focus and swallows typing).
- **A suggested strong password is saved the moment it's filled** (as Safari does), without a username; the
  form's submit then adds the username. So the password can't be lost if the site never reports a submit.
- **CSV import merges on host + username** (the file's password wins); export uses Safari's columns, which
  Chrome, Firefox and most managers import. Rejected: reading other browsers' password stores directly
  (Chrome's needs its Keychain key, Safari's isn't readable at all).
- **The vault key is cached in memory for the launch** (`KeyCache` in `PasswordVault.standard()`), after the
  first read. Without it every read and write went to the Keychain, and an ad-hoc build prompted each time.
  The key is only as exposed as the decrypted logins already in memory. Rejected: reading it once at launch
  (would touch the Keychain even when passwords are never used).
- **`BrowserFeature.passwords`**, on by default. Off removes the script and handler from every web view and
  keeps the saved logins. The manager is made when a page first reports a sign-in field (or Settings/setup
  needs it), and the vault is read then; at launch only the small script and handler exist.

## 2026-11-29 — Page tools: phase 7, batch 1 (Claude)
- **One SwiftPM target per feature under `Sources/Features/`** (`Reader`, `DarkMode`, `PageTranslation`,
  `Screenshots`, `MediaControls`). They depend on BrowserCore, DesignSystem and WebEngine, never on Shell or each
  other. Shell's `PageTools/` is the only glue. Rejected: one big `Features` target (every feature's code and
  resources in one module, harder for two AIs to work on side by side).
- **Two bundled JS libraries (new dependencies).** Both were fetched from npm and checked against the registry's
  SHA-512 integrity values, then committed as SwiftPM resources with their licenses next to them:
  - `@mozilla/readability` 0.6.0 (Apache-2.0): `Readability.js` (90 KB, sha256 starts 34dcab3d0832d001) and
    `Readability-readerable.js` (4 KB, a98d28805804c198).
  - `darkreader` 4.9.135 (MIT): `darkreader.js` (362 KB, 6bc5cb7bc3dd4014).
  They're read from disk the first time they're needed, not at launch. To update one, replace the file, check the
  npm integrity, update the version here, and run `swift test --filter FeaturesTests`. Rejected: writing our own
  article extractor or dark theme (years of edge cases these projects already handle).
- **Every feature is on by default and costs nothing until used.** `BrowserSettings.disabledFeatures` lists the
  ones turned off (so new features start on). Off means: no menus or buttons, no page scripts, no per-page checks,
  no observers.
- **Reader shows in its own `WKWebView` over the page**, with JavaScript off, a non-persistent data store and a
  strict CSP, loaded with `loadHTMLString(baseURL: pageURL)` so relative images work. The tab's page stays as it
  is underneath, so closing Reader is instant and scroll position is kept. Readability runs in its own content
  world on a clone of the document. Rejected: replacing the page's DOM (breaks Back and the page's own scripts).
- **"Is this an article?" is checked once per finished page** with Readability's `isProbablyReaderable`, so the
  Reader button only shows where it will work. Extraction also refuses pages with under 140 characters of text.
- **Dark mode is a user script in every profile** (`WebProfile.setFeatureScript`, new): Dark Reader's engine,
  guarded so it only loads once per page, plus a tiny snippet with the mode and off-sites. Main frame only, at
  document start, so pages don't flash white. Open pages are updated right away with `DarkModeScript.update`.
  "When my Mac is in dark mode" uses Dark Reader's `auto`, which follows the page's `prefers-color-scheme`.
  Rejected: CSS `color-scheme` forcing (most sites ignore it) and iframes (too slow on ad-heavy pages).
- **Tab sound uses two private WebKit calls, guarded:** `_isPlayingAudio` (watched with KVO) and `_setPageMuted:`
  (bit 0 of `_WKMediaMutedState` = audio muted). Both are checked with `instancesRespond(to:)`; if either is
  missing, `TabAudio.isSupported` is false and the speaker and Mute Tab simply don't appear. These are the same
  calls Safari's own tab mute uses; there's no public API. The mute choice is kept per tab and re-applied when a
  tab wakes from sleep.
- **Picture in picture needs a private WebKit preference, guarded:** macOS web views refuse
  `requestPictureInPicture()` ("NotSupportedError") unless `WKPreferences._allowsPictureInPictureMediaPlayback`
  is on. It's public only on iOS (`WKWebViewConfiguration.allowsPictureInPictureMediaPlayback`); Safari turns it
  on. `WebProfile` sets it through KVC only when `preferences.responds(to: "_setAllowsPictureInPictureMediaPlayback:")`,
  like developer extras; without it, View ▸ Picture in Picture shows "This video can't play in picture in
  picture." It's on whether or not the Audio feature is, so sites' own PiP buttons work too (it costs nothing).
  The old fallback to `webkitSetPresentationMode` was dropped: it reported success when WebKit had refused.
- **Picture in picture goes through the page's own video element** (`requestPictureInPicture`, falling back to
  `webkitSetPresentationMode`) via `callAsyncJavaScript`, which WebKit treats as a user gesture.
- **Translation uses Apple's Translation framework on device.** On macOS 15 a `TranslationSession` can only come
  from SwiftUI's `.translationTask`, so each window has a zero-size `PageTranslationHost` once a page has been
  checked. On macOS 26 an installed language pair is used directly. Text nodes and a few attributes are swapped
  in place in their own content world (so pages can't read the originals) and restored exactly by "Show original".
  `@preconcurrency import Translation` is used because `TranslationSession` isn't `Sendable`; each session is
  used by one job, one awaited call at a time (comment in `PageTranslationModel.swift`). The language is guessed
  with NaturalLanguage from page text, trusting `<html lang>` only when the text agrees. Rejected: a cloud
  translation service (privacy, and a server we'd have to run).
- **Translation is lazy: what's on screen first, the rest as you scroll** (changed after the in-app check).
  Apple's on-device translation measured about 0.3 s per short piece of text and ~0.7 s per sentence on the
  M1 test Mac, whether pieces are sent separately, joined, or in parallel (parallel gained ~14%). French
  Wikipedia has ~7,500 text pieces, so translating everything up front took ~30 minutes. Now the page script
  groups identical text (translated once), skips hidden text until it's shown, and hands out batches in
  order: on screen (main content before menus), then 600 pt around it. The first batch is 12 pieces so the
  page changes within seconds; later batches are 24. "Translated" shows once the screen is done, and the job
  keeps translating what scrolls near (a cheap check every 0.7 s, skipped when nothing moved) until "Show
  original", another translation or navigation. Rejected: translating the whole page (too slow) and a cloud
  service (privacy).
- **Screenshots:** visible area and area use `takeSnapshot`; full page renders WebKit's PDF of the page and
  rasterizes it off the main thread, capped at 16,384 px a side. The editor is its own window (marks stored in
  image pixels, rendered with Core Graphics for export). ⌘S in the editor is caught by the editor, because the
  app menu's ⌘S is Toggle Sidebar.
- **⇧⌘R is Reader, like Safari;** Reload Ignoring Cache moved to ⌥⌘R (Safari's "Reload Page From Origin").

## 2026-11-29 — Onboarding, Settings and Import (Claude)
- **Import is its own SwiftPM module (`Import`)**, depending only on BrowserCore, Foundation and the system
  SQLite. It reads other browsers' files (Chromium JSON and SQLite, SNSS session files, Arc's
  `StorableSidebar.json`, Firefox's `places.sqlite`, Safari's plists and `History.db`, Netscape HTML) and
  returns plain values; Shell's `BrowserImportModel` writes them into the library and windows. It's only
  touched when the user opens Import, so it costs nothing at launch. SQLite files are copied (with their
  `-wal`) before opening, because the other browser may have them open and locked. Rejected: putting it in
  BrowserCore (too much file-format code for the iOS core) or GRDB (still no new dependency).
- **One kind failing doesn't sink the others.** `BrowserImporter.read` returns whatever it could read and
  only throws when every requested kind failed (or macOS denied access). A browser update that changes one
  file format then breaks one checkbox, not the whole import.
- **Chromium-family folders macOS won't let Wisp list are still shown**, with a guessed "Default" profile and
  `needsFullDiskAccess`, so setup can ask for access instead of the browser silently missing.
- **Themes and Chrome apps are left out of imported extensions**; only regular extensions are offered.
- **Not imported (yet):** Firefox/Zen open tabs (`sessionstore.jsonlz4` is Mozilla's own LZ4 framing),
  Orion open tabs (an archive of Orion's private classes), Arc Space icons that are SF Symbol names (only
  emoji are kept), Chromium tab groups and closed-tab files.
- **Safari needs Full Disk Access.** macOS hides `~/Library/Safari` from other apps. Setup explains this, opens
  System Settings at the right pane, re-checks when Wisp becomes active again, and offers importing an
  exported bookmarks file instead. Rejected: asking for access up front (scary for people who never used Safari).
- **Open tabs:** Arc's Spaces become Wisp Spaces (an existing Space with the same name is reused) with their
  pinned tabs; Chrome-family session files are read best effort (the format is undocumented) and go into the
  current Space. Imported tabs are added asleep: no web view until selected.
- **Extensions are reinstalled from the Chrome Web Store by id**, through the same download, signature check
  and one permission sheet as a normal install. Files are never copied from the other browser's profile.
- **Bookmarks got folders (library schema v2):** a `folder` column holding the path joined with U+001F (a
  character that never appears in names). Older libraries are migrated with `ALTER TABLE … ADD COLUMN`.
  Imports skip URLs already bookmarked. Rejected: a separate folders table (folders are only shown, never
  edited yet; it can be added when bookmark editing is).
- **`hasCompletedSetup` decodes as true when missing**, so people who used Wisp before setup existed never see
  the welcome screen; new installs start with it false. `WispShowOnboarding` in user defaults forces it for
  testing.
- **Setup writes settings as you go** (no "Apply" at the end), so the live preview is the real thing and
  quitting halfway keeps what you chose. Closing the window counts as "Start browsing".
- **Setup and Settings live in Shell folders (`Shell/Onboarding`, `Shell/Settings`, `Shell/Setup`)**, not
  separate modules as ARCHITECTURE.md once planned. They're SwiftUI views over `SettingsStore` with no state of
  their own worth isolating, and splitting them out would mean making half of Shell public. Pure parts (the
  settings search catalog, memory estimate, recommended extensions) are in `BrowserCore/Setup`.
- **Settings search** is a hand-written catalog of entries with keywords (`SettingsCatalog`), ranked title
  prefix, then title words, then keywords. Rejected: indexing the SwiftUI views (not possible without private
  API) or fuzzy matching (too many surprising hits).

## 2026-11-29 — Extension compatibility shim (Claude)
- **Store packages get `_wisp_compat.js` run first in their background.** WebKit lacks some Chrome events
  (`webNavigation.onHistoryStateUpdated` and others). An extension that adds a listener to one at startup
  throws, its whole background fails, and every message from its pages goes unanswered (Vimium did nothing at
  all). The shim adds do-nothing events, only where they're missing and only in namespaces the extension can
  use. Classic backgrounds get it prepended; module backgrounds get `import "/_wisp_compat.js"` as their first
  import (imports run before the module's own code, in order). It's written when a store extension loads,
  marked so it's never added twice, and re-applied to new versions after updates.
- **Why change the extension's files:** WebKit has no public hook to run code before an extension's
  background, and rewriting the manifest to a wrapper script would need two background flavours (page vs
  worker). WebKit doesn't check package hashes, and the CRX signature was already verified before unpacking.
- **Not stubbed:** missing namespaces (`bookmarks`, `history`, `sessions`, `search`, `notifications`).
  Extensions test for those before using them, and a fake one that never answers would be worse than none.
  Developer folders ("Load unpacked…") are left alone: Wisp doesn't edit files it didn't unpack.
- **Extension pages send Wisp's Safari user-agent suffix** (the controller's `webViewConfiguration`), like
  tabs. WebKit's bare user agent names neither Safari nor Chrome, and Bitwarden's background stops when it
  can't tell which browser it's in. Claiming Safari is honest about the engine and matches the APIs it gets.
  Rejected: a Chrome token (extensions would then use Chrome-only APIs that WebKit lacks).

## 2026-11-29 — Extensions (Claude)
- **One `WKWebExtensionController` for the whole app**, not one per profile as PLAN.md said. Each extension
  then runs one background page instead of one per isolated Space, which matters on 8 GB. Every
  `WebProfile`'s web views get it (`WebProfile.extensionController`). Extension storage lives in the
  controller's own default store. Rejected: one per profile (N background pages, N copies of each
  extension's storage, and the user would have to set up an extension once per Space).
- **Created lazily.** `ExtensionsService` reads `extensions.json` at launch (a few KB) and creates the
  controller only if an extension is on, or when one is installed. With no extensions, Wisp creates no
  controller, no bridge and no background web views. The toolbar shows nothing until something is installed.
- **Web views made before the controller existed don't get extensions** (`WKWebViewConfiguration` is copied
  at creation). That only happens for the first install in a session; the install sheet says to reload open
  pages. Rejected: re-creating every open tab's web view (loses page state, and costs a burst of processes).
- **Private windows only run extensions the user allows** (Settings ▸ Extensions ▸ "Allow in private
  windows", off by default), via `WKWebExtensionContext.hasAccessToPrivateData`. WebKit treats pages whose
  data store isn't persistent as private, so isolated Spaces (persistent `forIdentifier:` stores) get
  extensions. Both are covered by `ExtensionsServiceTests`.
- **Chrome Web Store installs use a native button**, not a script on Google's page. `ChromeWebStore.extensionID`
  recognizes detail pages and the window shows a floating "Add to Wisp" chip. Rejected: rewriting the store's
  "Add to Chrome" button (breaks whenever Google changes the page, and injecting into Google's page is
  fragile). The package comes from Google's public update endpoint (`clients2.google.com/service/update2/crx`)
  over an ephemeral URLSession (no cookies), capped at 200 MB.
- **Every CRX3 is verified before unpacking** (`CRXPackage`): all RSA (Security) and ECDSA P-256 (CryptoKit)
  proofs must verify, and one proof's key must hash to the extension id. That's the same check Chrome does,
  so a package that isn't the one the store signed for that id is refused. Tested with a generated package
  and a real store package.
- **Unzipping uses `/usr/bin/ditto`**, then refuses the folder if it contains any symbolic link, so a package
  can't point outside its folder. Rejected: a ZIP library (new dependency) or our own inflate (more code to
  get wrong).
- **Files:** `Application Support/Wisp/Extensions/<id>/<version>/`, registry in `extensions.json`
  (`ExtensionRegistry`: what each extension is allowed and denied, on/off, pinned, private windows). Unpacked
  extensions ("Load unpacked…") are loaded from their own folder, never copied.
- **Install grants what the manifest asks for**, after the install sheet lists it in plain words
  (`ExtensionPermissionSummary`). Optional permissions requested later get a native prompt, and answers are
  saved. **An update that asks for more access isn't installed**; Settings says so and reinstalling asks
  again. Chrome instead disables the extension until you accept; skipping keeps the old version working.
- **Updates:** checked 60 s after launch, then every 6 h, but at most once a day, and only when store
  extensions are installed (one request for all of them).
- **Tab events come from snapshots**, not from instrumenting every tab mutation. After any change the bridge
  compares each window's tabs with the last snapshot on the next run-loop turn (`ExtensionTabChanges`, pure
  and tested): opened, closed, moved (a longest-common-subsequence diff, so a drag reports only the dragged
  tab), title/URL/loading/pinned changes and activation. Rejected: calling WebKit from each `TabStore`
  mutation (dozens of call sites, easy to miss one).
- **An extension's window is a Wisp window with all its Spaces' tabs**, so `chrome.tabs.query` sees tabs in
  Spaces you aren't looking at. Split view isn't exposed (Chrome has no such concept); both panes count as
  selected.
- **Popups** are WebKit's own `NSPopover`, anchored to the extension's toolbar button, else the extensions
  (puzzle) button, else the window corner.

## 2026-11-29 — Phase 4 navigation: archive, split view, Peek, mini windows, routing, overview (Claude)
- **Auto-archive defaults to 1 day**, like Arc. It closes unpinned tabs; protected are pinned tabs, each Space's
  selected tab (and its split partner), and busy pages (`TabWebController.isBusy`: audio, camera/mic,
  unsent text). Private windows never archive. It runs in `TabSleepCoordinator`'s existing loop, so there's
  no new timer. The policy is pure (`AutoArchivePolicy`) and tested.
- **`lastActivated` is now saved in the session**, so archive timing survives relaunch. Sessions from older
  builds start counting from the first launch of this one, so nobody loses tabs on upgrade.
- **Archived Tabs is a small JSON file** (`archive.json`), newest first. It keeps 30 days or 500 entries, and
  the same address archived again replaces its older entry. It's loaded only when something is archived or
  the list is opened. Rejected: storing it in the history database (needs a migration, and archived tabs
  aren't visits).
- **Split view pairs live in `TabStore`** (`TabSplit`, at most one split per tab, fraction 0.2–0.8). It's saved
  per Space. Selecting either tab shows the pair. The pane you clicked is the selected tab, so all page
  commands (⌘L, ⌘R, find, zoom) act on it.
- **The drop zone is an AppKit view over the web view** (`SplitDropCatcherView`), added only while a tab is
  dragged. The `WKWebView` sits above SwiftUI and would take the drop itself (opening the tab's URL).
  Rejected: SwiftUI `onDrop` on the page (never fires over a web view).
- **A split pair is drawn as one joined row** (sidebar) or chip (compact bar), left pane first, at the position of
  its first tab. `TabSplit.entries(for:splits:)` does the grouping and is tested. The tab order itself isn't
  changed, so un-splitting leaves tabs where they were.
- **Page containers in split view are positional**, so swapping panes moves each web view into the other
  container. `WebContainerView.show` only removes the web view it showed if that view is still its own subview.
  Before this, the right pane took back the web view the left one had just adopted, which blanked the left pane.
- **Pane focus uses an app-wide `leftMouseDown` monitor** that walks from the hit view up to a
  `WebContainerView`. The web view consumes clicks before SwiftUI's gestures see them. The monitor never
  consumes events.
- **Peek opens on ⇧-click, and for a pinned tab's link to a different site** (`ShieldsStats.site(for:)`,
  registrable domain). That's Arc's behavior, so pinned apps stay put. It's a setting. Peek has its own
  `TabWebController` in the opener's profile; "Open as tab" moves it into the store without reloading.
- **Links from other apps: new tab by default; a mini window is optional.** A mini window is an
  `NSWindowController` with one web view in the shared profile. "Open in Wisp" (⌘O) hands the controller to
  the frontmost window (`adoptFromMiniWindow`), again without reloading. Popups from a mini window go to a
  browser window, because WebKit needs a host for them.
- **Routing rules match by host and its subdomains, "www." is ignored, and the longest matching host wins.**
  Rules pointing at a deleted Space are ignored (the link opens by the default) rather than deleted.
  `LinkRouter` is pure and tested. Rejected: URL path patterns (more UI, rarely needed).
- **Tab overview thumbnails exist only while it's open.** Live pages are snapshotted at 360 pt wide, sleeping
  tabs reuse their sleep snapshot, and all are dropped on close. So it costs nothing when closed.

## 2026-11-29 — Spaces (Claude)
- **Definitions are app-wide, tabs are per window.** Spaces (name, SF Symbol, color, "keeps its own data") live
  in `BrowserSettings.spaces`, so every window offers the same ones and edits show everywhere at once. Each
  window keeps one `TabStore` per Space (saved in the session as `WindowSnapshot.spaces`). Rejected: one global
  tab list per Space shared by all windows (two windows can't show the same tab, since a web view has one
  parent), and a separate spaces.json (settings already persist, observe and decode tolerantly).
- **Favorites and history are shared by all Spaces** for now, like bookmarks. Per-Space favorites can come later.
- **Isolated Spaces use `WKWebsiteDataStore(forIdentifier: space.id)`**, one cached `WebProfile` per Space
  (`AppController.spaceProfiles`), created the first time a tab in that Space needs it. It gets the same Shields,
  prefetch and stats wiring as the standard profile. "Keeps its own data" is chosen at creation and can't change,
  because existing tabs' web views can't switch data stores. Moving a tab into a Space with a different store
  reloads it there, keeping its back/forward list.
- **Deleting a Space** closes its tabs in every window, then deletes its data store. WebKit refuses while
  anything still holds the store, so the delete retries for a few seconds, and launch removes any store whose
  Space no longer exists (`WebProfile.removeOrphanedIsolatedData`).
- **Tabs in hidden Spaces stay alive** (and keep their web views) until tab sleep frees them, so switching is
  instant. Only the shown Space's selected tab is protected from sleep.
- **The command bar's "Switch to Tab" is limited to tabs with the same profile** (via `OpenTabInfo.profileID`),
  so an isolated Space never offers, or gets offered, tabs signed in as someone else.
- **Swipe:** a local scroll-wheel monitor (next to the Control-Tab one) tracks trackpad gestures that *begin*
  over the sidebar; `BrowserCore.SpaceSwipeTracker` decides (mostly sideways, 40 pt, once per gesture). Swipes
  over the page are left to the page (back/forward). "Over the sidebar" is worked out from the layout and
  sidebar width (`BrowserWindowModel.sidebarContains`). Rejected: a SwiftUI gesture (no two-finger scroll
  gesture on macOS), an overlay view (would steal clicks from the tab list), and measuring the sidebar with a
  GeometryReader (tried first: the old sidebar's disappear could clear the frame after a layout change, and
  swipes silently stopped working).
- **Switch animation:** each Space's tab list is its own view (`SpaceTabList`, with its own selection-highlight
  namespace). ~~The old list leaves at once and the new one slides in 36 pt~~ — replaced 2026-11-30, see "Space
  switch slides side to side with a gust". A first version pushed both lists. It showed both at once
  ("doubling"): the shared highlight jumped between them, and when you reversed direction the outgoing list kept
  its old direction.
- **Private windows have no Spaces.**
- **Shortcuts:** ⌃1–⌃9 and ⌘⌥←/→ (Arc's). The Chrome-style ⌘⌥←/→ tab switching isn't used by Wisp, so
  there's no clash.
- **Focus is taken back from a web view before it's removed from the window** (`WebContainerView`). Otherwise a
  focused password field left secure input on system-wide while its Space was hidden. Found while testing Spaces;
  it could also happen when switching from such a tab to an empty one.

## 2026-11-29 — Cookie pop-ups: fallback for sites' own banners (Claude)
- **Why:** replit.com (and many sites) build their own banner with utility classes only, so no platform rule
  matches. Found by the owner's testing.
- **What:** when no known platform matched, `ConsentRejectScript` clicks a button only if all of these hold:
  - its whole label is a rejection ("Reject", "Decline", "Only necessary", and translations);
  - it's inside a box of under 3,000 characters within 8 levels whose text or attributes mention cookies or
    consent;
  - that box also has an "Accept"-type button.

  So a "Decline" on a meeting invite, or a cookie settings page without an accept choice, is never touched.
- **Rejected:** clicking any "Reject" button on the page (too risky), and a per-site list of selectors
  (endless).

## 2026-11-29 — Shields, second half: scriptlets, cookie pop-ups, HTTPS-only, stats (Claude)
- **Scriptlets are our own code.** uBlock Origin's scriptlet library (and AdGuard's) is GPLv3, so
  `WebEngine/ShieldsScriptlets` is a separate implementation of the documented behavior of the 30 most used
  ones (aliases resolved in `ScriptletCall`), covering ~98% of `+js` lines in uBO's lists (7.5k filters on ~3.9k
  sites). Unsupported names (`trusted-*`, rare ones) are skipped and counted. Generic (`##+js`, no domain)
  scriptlets are skipped as too broad.
- **Scriptlets are injected per site, per page load.** `ScriptletIndex` (in the app, ~1.2 MB, ~5 µs per lookup)
  maps sites → calls; `WebProfile.applyShields` builds a page-world, document-start, main-frame user script
  with only the needed functions and swaps it into that web view's controller in `decidePolicyFor`. Tests
  confirm it runs before page scripts, including when a tab moves between sites. Pages on sites without
  scriptlets get no script at all. Rejected: one big script with the whole site map in every page (cost per
  page), the isolated world (scriptlets must patch the page's own globals). Not yet: iframes.
- **Cookie pop-ups: our own small "reject" clicker instead of bundling DuckDuckGo autoconsent.** Autoconsent
  (MPL-2.0) is ~200 KB of rules and runtime for every frame. `ConsentRejectScript` (isolated world, all frames
  but returns at once in frames that don't look like consent dialogs) knows ~25 platforms' reject buttons
  and clicks only those (text-checked for platforms with generic buttons), never "accept". It looks again as
  the page changes for 15 s, then stops. For OneTrust without a reject button it opens settings and rejects
  there, or closes settings without saving. It's a Shields-only script: not installed in web views where
  Shields are off. EasyList Cookie hiding stays as the fallback.
- **Shields-only scripts** (`setUserScript(_:named:requiresShields: true)`): the cosmetic and cookie scripts are
  only installed in controllers that have Shields on, alongside the per-site scriptlet script.
- **HTTPS-only is ours, per tab (`HTTPSOnlyState`).** WebKit's `upgradeKnownHostsToHTTPS` only covers its
  preload list. Main-frame `http://` loads are cancelled and retried as `https://`. Fallback to a warning page
  when the HTTPS load fails (except "no such host"/offline, which would fail over HTTP too), when it
  redirects straight back to `http://`, after 4 bounces between hosts, or after 10 s without an answer.
  "Continue" uses `wisp-internal://continue-http/<random token>`, accepted only from the warning page it was
  made for, and remembers the host for this run (per profile). Local names, IPs and custom ports aren't
  upgraded. Rejected: a permanent exception list (Safari and Chrome also forget).
- **Fraud warnings setting** toggles `isFraudulentWebsiteWarningEnabled` on one `WKPreferences` shared by every
  web view in a profile, so it reaches open tabs.
- **Stats** (`ShieldsStats`/`ShieldsStatsStore`): lifetime count and blocked requests per site (rough
  registrable domain, trimmed to 300 sites), saved to `shields-stats.json` at most every 10 s and on quit.
  Private windows aren't counted (`WebProfile.onBlockedRequest` is nil there). No "data saved" estimate: we
  don't know the size of a request that never happened, and a guessed number would mislead.
- **Compiling never fails on one bad rule.** If WebKit rejects a list, `ShieldsUpdater.compileSkippingInvalidRules`
  finds the rules that fail on their own by halving and compiles without them (a few seconds, only when
  needed). Found with a real `/metrics^|` filter that made a double `$`, now converted correctly.

## 2026-11-29 — Shields (Claude)
- **Filter lists are converted on the Mac, not on a server.** The original plan (DECISIONS/PLAN) was a Tools
  script plus a weekly GitHub Action publishing pre-converted lists. There's no repo hosting yet, and one code
  path is simpler, so `BrowserCore/Shields` converts EasyList-syntax filters to WebKit JSON and the lists are
  downloaded from their maintainers (easylist.to, pgl.yoyo.org, ublockorigin.github.io, fanboy.co.nz) with
  conditional GETs every 4 days. Nothing is bundled, so the lists' GPLv3 / CC BY-SA licenses don't touch the app.
- **Conversion runs in a helper process** (the app's own executable with `--wisp-shields-helper`, see
  `ShieldsHelper`). Converting + compiling ~165k rules peaks at ~220 MB and left ~108 MB behind in the process
  (malloc doesn't return it). In the helper it's gone when the process exits; the app only memory-maps the
  compiled lists (lookup takes ~1 ms). Rejected: converting in-process (breaks the 80 MB UI budget), an XPC
  service target (more project setup for the same result).
- **Levels:** Standard = EasyList + EasyPrivacy + Peter Lowe + uBO Unbreak. Strict adds uBO filters, Privacy and
  Badware. Cookie banners = EasyList Cookie (its own group, so the toggle doesn't rebuild ads). Annoyance lists
  and autoconsent come later.
- **What's converted:** request filters with `$third-party`, types, `$domain`, `$match-case`, `$popup`;
  `$document`/`$generichide`/`$elemhide` exceptions; `##`/`#@#` hiding (and `#?#` when it's only `:-abp-has`,
  which becomes native `:has`). Skipped (counted in `FilterConversionStats`): regex filters, `$csp`,
  `$redirect`, `$removeparam` and other options WebKit can't express, scriptlets (`+js`), procedural CSS. An
  invalid regex fails a whole list's compile, so the converter is strict rather than approximate.
- **List layout matters in WebKit:** `ignore-previous-rules` only cancels earlier rules *in the same list*. So
  each list repeats the exceptions that apply to it, hiding rules live in lists apart from request rules (a
  request exception like `@@||site.com^` also matches the page itself and would switch hiding off there), and
  `$domain=a|~b` becomes a rule plus an exception (WebKit can't combine `if-domain` and `unless-domain`).
  Network lists end with a rule that never blocks the top-level page, like Adblock Plus (following an ad link
  still works). Lists are capped at 80k rules (WebKit's limit is 150k).
- **Generic hiding is served per page, not by WebKit.** As a content-blocker list, ~14k generic selectors
  (EasyList) + ~15k (EasyList Cookie) cost **~10 MB in every tab's web process** (measured: 10.5 → 20.9 MB per
  simple page; request rules and site-specific hiding cost ~0). 97% of generic selectors start with a class or
  id, so those go into `GenericHidingIndex` (held once in the app, 4.5 MB), and `ShieldsCosmeticScript` (isolated
  world, main frame) reports the page's classes/ids and gets back only matching rules, like uBlock Origin. The
  ~900 selectors without a class/id stay in a small WebKit list. Rejected: keeping generic hiding in WebKit
  (+10 MB/tab), dropping generic hiding (leaves empty ad boxes and most cookie banners).
- **Per-site off switch = per-web-view content controllers.** `WebProfile.makeConfiguration` gives every web view
  its own `WKUserContentController` (same scripts and lists). `applyShields(for:to:)` adds or removes the lists
  before each main-frame navigation. Rejected: one shared controller with an allowlist rule appended to every
  list (needs a ~5 s recompile per toggle). Popups share their opener's controller (WebKit requires the given
  configuration), so toggling inside a popup affects its opener.
- **Blocked count uses private WebKit API**, guarded: `TabWebController` implements the
  `WKNavigationDelegatePrivate` method `_webView:contentRuleListWithIdentifier:performedAction:forURL:` and only
  reads `blockedLoad` after `responds(to:)`. If WebKit drops it, the count stays 0 and the badge just doesn't
  show. Public API has no way to learn what a content blocker did.
- **Clean links** strip click IDs and `utm_` tags in `decidePolicyFor` (main-frame GET, not reload/back-forward)
  by cancelling and loading the cleaned URL, plus in Copy Link. Query bytes are otherwise kept exactly
  (`percentEncodedQueryItems`). Site-specific IDs (`si` on YouTube/Spotify, `s`/`t` on X) only on those sites.

## 2026-11-29 — Prefetch and benchmarks (Claude)
- **Three prefetch levels:** Off, *Connect early* (default) and *Connect early and preload pages*.
  - Preconnect only opens a socket, so it's on by default.
  - Pre-rendering costs a whole web process (~50–150 MB) while you type, so it's opt-in. That fits the 8 GB / low-RAM goal.
  - Rejected: pre-rendering by default, like Chrome does on high-RAM machines.
- **Preconnect is a `<link rel=preconnect>` added by an isolated-world script**:
  - It triggers after an 80 ms hover, at most 8 origins per page, and never for the page's own origin.
  - This uses WebKit's own connection pool, which is the one the click will use.
  - Rejected: native `URLSession` warm-ups, because they use a different connection pool and don't help WebKit.
  - Rejected: `_webView:mouseDidMoveOverElement:`, because it's private API.
- **Pre-render only confident, non-search results, and only in new-tab mode:**
  - Confident means: bookmarked, typed before, or visited 3+ times; at least 2 typed characters; 250 ms debounce.
  - Searches are never pre-rendered, because that would send half-typed queries to the engine.
  - Current-tab mode (⌘L) isn't pre-rendered, because swapping in a different web view would lose that tab's back/forward list.
  - The hidden page records no history until it's adopted, and is discarded when the command bar closes.
- **What pauses prefetch:**
  - Low Power Mode pauses everything.
  - Low Data Mode pauses everything.
  - Critical memory pressure stops preconnect.
  - Any memory pressure or an expensive (cellular or hotspot) network stops pre-rendering.
- **`SystemMonitor` owns the system signals** (memory pressure, power state, `NWPathMonitor`), so tab sleep and prefetch share them.
  - The network monitor only runs while prefetch is on.
- **Profiles manage named user scripts** (`WebProfile.setUserScript(_:named:)`). WebKit can only remove *all* user scripts, so changing one rebuilds the set. Shields (phase 3) will use the same mechanism.
- **The benchmark lives in the app, behind an environment variable** (`WISP_BENCH_OUTPUT`), driven by `Tools/bench/run.sh`.
  - The app can measure its own launch time, tab switches and page loads precisely, and read helper-process memory with `proc_pid_rusage`.
  - Normal launches never create the runner.
  - It uses a private window and never saves the session.
  - It serves generated local pages, so numbers don't depend on the internet.
  - Rejected: XCUITest-based timing (slow, and less precise for these numbers).
- **Page-load comparison against Safari/Chrome/Arc on the 50-site list is deferred.** It needs those browsers automated, and makes more sense once Shields exist (phase 3).

## 2026-11-29 — Tab sleep (Claude)
- **Sleeping = dropping the `WKWebView`.** `TabWebController.sleep` archives `interactionState` (back/forward list,
  scroll), keeps a JPEG snapshot, and tears the web view down, which ends its WebContent process. Waking is just
  `ensureWebView()`, the same path as session restore. Rejected: hiding/suspending web views (they keep their memory).
- **Three adaptive triggers, decided in pure `BrowserCore.TabSleepPolicy`:** the user's idle timeout (default 30 min);
  an app-wide awake budget for background tabs scaled to RAM (6 on 8 GB, 12 under 24 GB, else 24) with a 60 s grace
  period so quick switching never reloads; and macOS memory pressure (warning = a quarter of the timeout, at most
  5 min; critical = anything idle 15 s). "Never" turns off all three, because it's an explicit user choice.
- **Busy pages stay awake:** audio playing (`requestMediaPlaybackState`), camera/mic, full screen, and edited form
  text or a non-empty focused contenteditable (checked by a script in our own content world, invisible to the page).
  "Sleep Tab" in the tab context menu skips the check, because the user asked.
- **Snapshot is taken at sleep time, at half resolution, as JPEG** (tens to a few hundred KB), and freed once the
  woken page finishes loading (or after 4 s). Rejected: snapshot on every tab switch (GPU readback on a hot path for
  tabs that mostly never sleep) and full-resolution images (several MB each).
- **A restored page's reload isn't a history visit** (`isRestoringState`). This also fixes session restore, which
  previously bumped the visit count of every tab you reopened.
- **One coordinator, one loop:** a 60 s `Task.sleep` with 20 s tolerance plus a `DispatchSource` memory-pressure
  source. No per-tab timers.
- **Testing hook:** `defaults write com.wisp.browser WispDebugTabSleepBudget -int 1` lowers the awake budget so sleep
  can be seen in about 2 minutes. Remove it with `defaults delete com.wisp.browser WispDebugTabSleepBudget`.

## 2026-11-29 — History, favorites and downloads (Claude)
- **History uses the system SQLite (with FTS5) directly, not GRDB.** macOS and iOS ship SQLite 3.4x with FTS5
  enabled, and our needs are a handful of queries in one actor (~350 lines). That keeps the dependency count at zero
  and the binary small. Rejected: GRDB.swift (good library, but a dependency we don't need yet). If queries multiply
  (sync, import), revisit. GRDB is removed from the AGENTS.md allow-list.
- **Ranking happens in Swift** (`HistoryRanker`), on at most 300 FTS hits ordered by bm25. Easy to test and tune.
  **One-character queries skip FTS** and scan by host prefix, newest first, limit 200: an FTS match on "s" touched
  most of a 100k-row table and took 55 ms (budget 30 ms); the host scan takes ~1.5 ms.
- **Search engine suggestions are opt-in (off by default)** and never used in private windows, because they send
  keystrokes to the engine. Requests use an ephemeral session with no cookies.
- **Favorites are bookmarks with a flag**, not a separate table. Clicking one selects an already-open tab for that
  site (Arc behavior) instead of always opening a new one.
- **Drag end is detected by polling the mouse buttons** (every 200 ms, only during a drag), because SwiftUI's
  `onDrag` has no end callback and drops outside a target never reach our delegates. Rejected: AppKit drag sources
  for every row (much more code).
- **Downloads list is in memory only** for now (cleared on quit), like Arc. Download progress is polled, not
  KVO-observed, to avoid cross-thread `Progress` observation under Swift 6.
- **A new tab that only produced a download closes itself** (Safari/Chrome behavior). Verified the download
  continues after its web view is gone.

## 2026-11-29 — Foundation decisions (Claude)
- **Engine: system WebKit (`WKWebView`).** Tiny app, free security patches with macOS. Rejected: bundling WebKit
  or Chromium (hundreds of MB, and we'd own engine security updates).
- **Minimum macOS 15.4.** It's the first version where third-party apps can load web extensions (`WKWebExtension`).
  Rejected: macOS 14 (no extensions possible).
- **AppKit window + SwiftUI chrome + AppKit-managed web views.** See ARCHITECTURE.md. Rejected: pure SwiftUI
  `WebView` (re-creation risk, less control over focus/first responder).
- **XcodeGen; the generated `.xcodeproj` is git-ignored.** `project.yml` is easy to merge for two AIs.
  Rejected: committing `.pbxproj` (constant merge conflicts).
- **One local Swift package (`WispKit`) with several targets.** Clear module boundaries without many Package.swift files.
- **Safari-compatible user agent** (`Version/<installed Safari version> Safari/605.1.15`). Without the Safari token, Google
  and others serve degraded pages to unknown WebKit browsers.
- **Web Inspector enabled** (`isInspectable` + the long-standing `developerExtrasEnabled` preference, guarded by a
  `responds(to:)` check) so "Inspect Element" works like in Safari.
- **New tab = command bar, no page.** Zero web processes until the user actually goes somewhere.
- **Tab insertion:** in sidebar layouts new tabs go to the top of the list (Arc-like); in compact layouts they go
  to the end (Chrome/Safari-like). Tabs opened from a link go right after their parent in both.
- **Control-Tab:** recently-used order by default (Arc/Safari presets). The Chrome preset uses in-order, and it's
  a setting. (Suggested by ChatGPT; preset split by Claude.)
- **Closing a tab selects the most recently used remaining tab.**
- **Session restore keeps the last window's tabs** even if you close that window before quitting (Chrome's "continue where you left off").
- **Default search engine: Google**, and onboarding (phase 6) will ask.
