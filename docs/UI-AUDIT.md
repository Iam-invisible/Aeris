# Wisp UI audit: stock macOS pieces replaced with Wisp's own

_2026-11-30, updated 2026-12-01, Claude. Goal: everything you see or touch in Wisp looks and behaves like Wisp, not macOS parts bolted
on. Decision and reasons: DECISIONS.md "Wisp's own controls everywhere; a short list kept native on purpose"._

How it works now: each window's root has `.wispControls()` (DesignSystem/WispControls.swift). It makes every
`Toggle` a Wisp switch, every `ProgressView` a Wisp bar or wind spinner, every `Form` Wisp's section cards, every
`LabeledContent` and `DisclosureGroup` a Wisp row, turns off macOS's blue focus ring (Wisp's controls draw their own
in the window's tint), and hosts the window's Wisp sheets, alerts, pop-ups and tooltips. The app's `AccentColor`
asset is Wisp's black (graphite in dark mode) instead of blue, so anything macOS still draws follows the brand.

Legend: [x] replaced · [~] kept native on purpose (reason given) · [ ] not done

## Controls (DesignSystem)
- [x] `Toggle` (switch) → `WispSwitchToggleStyle` (`.wisp`, default under `.wispControls()`), `WispSwitch`
- [x] `Toggle` (checkbox) → `WispCheckboxToggleStyle` (`.wispCheckbox`), `WispCheckbox`
- [x] `Picker` menu style → `WispMenuPicker` (opens a `.wispPopover` card; ↑/↓, Return, Escape; VoiceOver sees a picker)
- [x] `Picker` segmented → `WispSegmentedPicker` (now with Wisp focus rings)
- [x] `Picker` radio group → `WispRadioGroup` (new)
- [x] `Slider` → `WispSlider` (now focusable, ← / → adjust)
- [x] `Stepper` → `WispStepper` (new; none were in use)
- [x] `DatePicker` (time) → `WispMenuPicker` of 15-minute times (Settings ▸ Study ▸ School hours)
- [x] `TextField` / `SecureField` `.roundedBorder` → `.wispField()` (soft fill, tinted edge while typing)
- [x] search fields → `WispSearchField` (`AppPageSearchField` now wraps it)
- [x] `Button` `.borderedProminent` / `.bordered` / `.link` / `.borderless` → `.wispPrimary` / `.wispSecondary` /
      `.wispLink` / `.wispText`; also `.wispDestructive`. Default for buttons in forms, sheets, app pages and setup
- [x] `ProgressView` → `WispProgressViewStyle` (bar), `WispProgressBar`, `WispProgressRing`, `WispSpinner` (wind lines)
- [x] `Form` `.grouped` → `WispFormStyle` (`.wisp`; `.wispInline` in sheets)
- [x] `LabeledContent` → `WispLabeledContentStyle`
- [x] `DisclosureGroup` → `WispDisclosureGroupStyle`
- [x] `Divider()` outside menus → `WispDivider()` (now also `.vertical`)
- [x] section headers → `WispSectionHeader`; grouped rows → `WispCard`; list rows → `WispListRow`
- [x] `.help` tooltips → `.wispHelp` (Wisp's glass tag, drawn in the window; falls back to `.help` in a window
      without the host, such as the mini window's thin bar)
- [x] dropdown `Menu` buttons in Wisp's UI → `WispActionMenu` (extension "…", compact bar's Space menu)
- [x] `ColorPicker` (Boosts ▸ Style ▸ Text/Background) → `WispColorWell` (swatches and a hex field)
- [~] `GroupBox`, `Table`: none in use

## Containers
- [x] `.sheet` → `.wispSheet(isPresented:)` / `.wispSheet(item:)`: a card on a soft scrim inside the window, Escape
      closes, `@Environment(\.wispDismiss)`. Space editor, Tidy tabs, Compare tabs, add extension, make web app,
      privacy card, password editor, Spaces (Settings and setup)
- [x] `.alert` / `.confirmationDialog` → `WispDialog`, `.wispConfirm` (Rename tab, Couldn't add the extension, Remove
      web app, Delete password)
- [x] `NSAlert` from app code → `WispAlert` + `WispAlertCenter` (shown in the window as a Wisp dialog, `NSAlert`
      only when that window has no host): Delete Space, Clear History (time range as a Wisp menu), extension asks
      for more access, add unpacked extension, couldn't load extension, remove extension
- [x] pages' `alert()` / `confirm()` / `prompt()` → `PageDialogs.present` (WebEngine) → `WispAlert`
- [x] `.popover` → `.wispPopover` (done earlier; DECISIONS 2026-11-29)
- [x] `ContentUnavailableView` → `WispEmptyState` (History and Archived tabs "No matches")
- [x] `List` → History keeps a `List` for macOS's multi-select, arrow keys and Delete, styled Wisp (no background,
      Wisp headers, brand accent selection); Activity Monitor and Archived tabs are now Wisp cards and rows
- [x] `.contextMenu` → `.wispContextMenu` (a Wisp menu card at the pointer; submenus such as "Move to Space" and "Add
      to Folder" open in place as `WispSubmenu`): tabs (sidebar, compact bar, split), Spaces, folders, favorites,
      start page tiles, downloads, extensions, History rows, Activity Monitor, notes, highlights, lecture notes, the
      sound mixer, the mini player. Menus built in code use `WispMenuItem` + `WispMenuCenter`
- [x] the page's right-click menu → a Wisp menu (`PageMenuScript` + `PageMenuPresenter`): links, images, selected
      text, the page (Back, Forward, Reload, Share, Print, Inspect Element), plus features' items (Explain Simply,
      Highlight, Select Text in Image)
- [x] a page's drop-downs (`<select>`) → a Wisp menu under the control (groups, disabled options, keyboard)
- [x] the share sheet (`ShareLink`, `NSSharingServicePicker`) → `WispShare` rows; "More…" still opens macOS's sheet
- [x] a site asking for the camera or microphone → a Wisp dialog
- [~] right-click in text fields and on videos, and any ⌥-right-click: WebKit's menu (spelling, Writing Tools,
      autofill, media controls)
- [~] the menu bar and the Dock menu: macOS's
- [~] scroll bars: macOS's overlay scrollers. They follow the user's "Show scroll bars" setting and stay out of the way
- [~] `NSOpenPanel` / `NSSavePanel` / print panel, Touch ID (`OwnerCheck`), macOS's own privacy prompts (first use
      of the camera, notifications), notification banners, Look Up's popover: the system's, kept native

## Accent
- [x] Space icons in lists (Settings ▸ Spaces, setup preview, setup's Spaces step): ink glyph on a neutral tile
      (`SpaceBadge`), not a white glyph on the Space's gradient; the editor's chosen icon is outlined in ink
- [x] `Color.accentColor` in Wisp's views → `.tint` (Features toggles' icons, assistant modes, passwords' key, import
      choice, favorites drop target, page tool buttons, notes links, reader size dots, screenshot tools, autofill menu,
      save password prompt)
- [x] App `AccentColor` asset: blue → Wisp's black / graphite (covers List selection and anything macOS still draws)
- [x] Separate panels (save password prompt, autofill menu, screenshot editor, mini window bar) set
      `.tint(WispPalette.accent)`, since they're outside the browser window's tint
- [x] Shortcut recorder (`NSButton`): bezel → Wisp pill, tinted edge while recording
- [~] Text selection highlight and the system accent when the user picked one in System Settings: macOS's choice,
      respected

## Where
- [x] Settings: every pane (General, Appearance, Tabs, Shortcuts, Spaces, Search + Bangs, Features + assistant modes,
      Power tools + site limits + page watch + calm presets, Study + school hours, Passwords + editor, Privacy
      (Shields), Extensions, Speed & Memory, Import), the sidebar and search
- [x] App pages: History, Activity Monitor, Archived tabs, About (already brand type)
- [x] Onboarding and setup: buttons, privacy level (segmented), search engine and link target (radio groups), motion
      (segmented), checkboxes, menus, Spaces sheet
- [x] Import: browser choice (tint), profile menu, checkboxes, progress
- [x] Command bar, find bar, start page, places: already Wisp's; command bar divider now `WispDivider`
- [x] Downloads, Shields, quick settings, sound mixer, mini player cards: already Wisp pop-ups; progress now Wisp's
- [x] Passwords: vault (Settings), editor sheet, save prompt, autofill menu
- [x] Extensions: settings rows ("…" menu), install sheet, permission ask, errors
- [x] Notes (segmented tabs), Boosts (menus), Focus, page watch, study tools (answer field, transcript search),
      assistant panel (already custom field), plan cards, tab folders (already custom field)
- [x] Sheets: Tidy Tabs, Compare Tabs, Space editor, make web app, privacy card
- [x] In-page HTML: can't open page, not secure (HTTPS-only), focus/site-limit block → `WispPageTemplate` (brand type,
      ink capsule button, quiet links, faint wind lines, reduced-motion aware). Reader links: ink with underline
      instead of blue
- [~] Web app runner (`WebAppRuntime`, its own process and app): its two `NSAlert`s and menus stay macOS's. It can't
      use DesignSystem (module rule) and is meant to feel like a plain Mac app for one site
- [x] Screenshot editor's save error and Share: a Wisp dialog and Wisp's share menu

## Accessibility
- [x] VoiceOver: switches, checkboxes and steppers use `accessibilityRepresentation` of the stock control, so they
      read as before; a Wisp menu is a button with the label, the current choice and an adjust action (a `Picker`
      representation left it out of the accessibility tree); sliders and progress report values; dialogs are modal; section headers are headers
- [x] Keyboard: Wisp focus ring (window tint) on switches, checkboxes, buttons, menus, segments, radio buttons,
      sliders, menu rows; menu cards take ↑/↓/Return/Space/Escape; sheets close with Escape (left to an open card
      first); default buttons keep Return
- [x] Modal sheets disable underlying SwiftUI controls and hide them from accessibility. The browser key monitor yields to the window's sheet.
- [x] Spaces support drag and drop, per-row move buttons, the context menu and named accessibility actions.

## Release review · 2026-12-20
In a separate Debug app with temporary home and simulated tabs, reviewed 11 in-window pages and all 12 Settings panes in Aqua and Dark Aqua. Also inspected the start page, split view, overview and Notes, Study, Lecture, Boost and Assistant panels. Confirmed ⌘L, Control–Tab, and Escape for the switcher, overview and address field. In Settings, Tab reached the Space editor's text field. Escape dismissed the editor and the confirmation alert separately while keeping Settings open. The alert returned Cancel.

The review found unnamed icon controls on Canvas and Live Tabs, pointer-only card motion and inaccessible command suggestion selection. Added names, keyboard movement and resizing, named card actions and a press action on suggestions. Arrows on a focused title move 16 points. Shift resizes and Return brings the card forward.

## Not done / follow-ups
- [ ] The off-screen AppKit accessibility tree exposed window chrome only. Repeat with VoiceOver and Full Keyboard Access on, including tabbing around nested sheets, card actions, moving Spaces by pointer and keyboard, and the minimum window size. No screen-reader certification is implied.
- [ ] Try real account flows, third-party permission prompts, streaming, hardware and external applications separately. The render pass used isolated sample data.
- [ ] Check right-click menus in the running app (needs a real right-click; see HANDOFF)
