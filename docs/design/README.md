# Wisp design explorations

The design canvas from December 2026, where Wisp's next look was worked out. The live, clickable canvas is the
"Wisp design language" artifact in Claude (owner-only). `canvas/` keeps a copy of every board so the work survives
without it: each `.dc.html` is one board, `canvas.json` is the canvas's index (pages, positions, sizes).

The boards only render inside the Design canvas (they load its `support.js`), so to see them again open the
artifact, or create a new Design canvas and upload these files.

## Pages

| Page | Boards | What it is |
|---|---|---|
| Haze | `Main`, `Type`, `Components` | First exploration: 24 core colors in four moods (Electric, Soft, Earthy, Deep), 4 blacks, 4 whites, glass levels (Veil, Frost, Mist), 8 typefaces |
| Cobalt | `CobaltNewTab`, `CobaltKit` | A dashboard-style new tab with a navy-to-cobalt vertical gradient, Inter Display type at regular weight with tight tracking, 12 px corners 8 px apart |
| Champagne | `ChampagneLight`, `ChampagneDark` | The Cobalt layout in white and black, with a picker of 12 elegant colors (Champagne, Pearl, Sage, Rose, Bordeaux, Emerald, Midnight, Mauve, Terracotta, Mocha, Slate, Plum) |
| Sage | `SageWisp` | **The pick.** Wisp's real window (sidebar, start page, command bar) in Sage, white and black |

## Sage, the chosen direction

Muted grey-green: fresh and calm, elegant without being loud.

| Token | Hex | Use |
|---|---|---|
| pale | `#F4F6EF` | Top of light panels, window top |
| mid | `#B9C6A8` | Bottom of light panels |
| deep | `#556348` | Accent and decimals in light mode |
| darkest | `#0A0D09` | Top of dark panels |
| darkMid | `#5A6B4E` | Bottom of dark panels |
| glow | `#CFDBBF` | Accent, pills and decimals in dark mode |

The design language:
- **Panels** are vertical gradients: pale into sage with near-black text (white), near-black into deep sage with
  white text (black). 12 px corners, 8 px apart.
- **Figures** are big, regular weight, tightly tracked; the decimals or unit are in the accent color.
- **Buttons**: black pills in white, pale-sage pills with black text in black.
- **Type**: Inter Display on the canvas; in the app the system font (SF Pro) at regular weight with tight
  tracking, which looks almost the same and adds nothing to the download.
- Favicon tints stay muted; no bright gradient tiles.

In the app, Sage is a Space color (`SpaceColor.sage`, `WispSage` in DesignSystem). Pick Black & white for a Space
to go back to the old look.
