import Foundation

/// The CSS that gives Wisp's styled Spotify themes their character beyond colors: a spinning record, a neon
/// sunset, a terminal, floating panels. Each goes on top of its `SpicetifyColorScheme`, like a Spicetify theme's
/// `user.css`, and uses its `--spice-*` colors.
///
/// Why it's careful: Spotify's class names are hashed and change with every release, so every rule hangs on an
/// element id, a `data-testid`, an Encore class or a tag. "Playing" is read from the play button: its pause icon's
/// path (any language) or its English label. If Spotify changes a hook, that one touch goes away and the rest of
/// the theme stays. Motion only runs when macOS's Reduce Motion is off.
enum SpotifyThemeStyles {
    /// Matches pages where a song is playing (the play button shows its pause icon).
    private static func whilePlaying(_ selector: String) -> String {
        """
        body:has([data-testid="control-button-playpause"] path[d^="M2.7 1a"]) \(selector),
        body:has([data-testid="control-button-playpause"][aria-label="Pause"]) \(selector)
        """
    }

    /// A vinyl record: label in the button color, a spindle hole, grooves and a sheen.
    private static let vinyl = """
    radial-gradient(circle, var(--spice-main) 0 3%, var(--spice-button) 3.5% 30%, #0c0a09 31% 33%, transparent 33.5%),
      conic-gradient(from 20deg, transparent 0 8%, rgba(255,255,255,0.22) 12%, transparent 18% 58%, rgba(255,255,255,0.16) 62%, transparent 68%),
      repeating-radial-gradient(circle, #121010 0 1px, #39322c 1.5px 3px)
    """

    // MARK: Turntable

    static let turntable = """
    @keyframes wisp-spin { to { transform: rotate(360deg); } }
    /* The cover in the player bar is a record on the platter. */
    [data-testid="now-playing-widget-v2"] [data-testid="cover-art-container"] {
      position: relative; border-radius: 50% !important; overflow: hidden !important;
      box-shadow: 0 0 0 2px #0c0a09, 0 0 0 4px var(--spice-misc), 0 4px 14px rgba(0,0,0,0.6) !important;
    }
    [data-testid="now-playing-widget-v2"] [data-testid="cover-art-container"] img {
      border-radius: 50% !important;
      -webkit-mask: radial-gradient(circle, transparent 0 8%, #000 8.5%); mask: radial-gradient(circle, transparent 0 8%, #000 8.5%);
    }
    [data-testid="now-playing-widget-v2"] [data-testid="cover-art-container"]::after {
      content: ""; position: absolute; inset: 0; border-radius: 50%; pointer-events: none;
      background: repeating-radial-gradient(circle, rgba(0,0,0,0.22) 0 1px, transparent 1px 3px),
        radial-gradient(circle, var(--spice-sidebar) 0 7%, transparent 7.5% 34%, rgba(0,0,0,0.35) 35% 100%);
    }
    @media (prefers-reduced-motion: no-preference) {
      [data-testid="now-playing-widget-v2"] [data-testid="cover-art-container"] > * {
        animation: wisp-spin 3.6s linear infinite paused;
      }
      \(whilePlaying("[data-testid=\"now-playing-widget-v2\"] [data-testid=\"cover-art-container\"] > *")) {
        animation-play-state: running;
      }
    }
    /* Album and playlist covers sit in a sleeve with the record half out. */
    [data-testid="entity-header"] button:has(img) { position: relative; overflow: visible !important; margin-inline-end: 64px !important; }
    [data-testid="entity-header"] button:has(img) img { position: relative; z-index: 1; box-shadow: 6px 0 18px rgba(0,0,0,0.55); }
    [data-testid="entity-header"] button:has(img)::before {
      content: ""; position: absolute; z-index: 0; top: 3%; bottom: 3%; left: 38%; aspect-ratio: 1; border-radius: 50%;
      background: \(vinyl); box-shadow: inset 0 0 0 1px rgba(255,255,255,0.18), 0 6px 22px rgba(0,0,0,0.6);
      transition: left 0.5s cubic-bezier(0.2, 0.8, 0.2, 1);
    }
    [data-testid="entity-header"] button:has(img):hover::before { left: 52%; }
    @media (prefers-reduced-motion: no-preference) {
      [data-testid="entity-header"] button:has(img)::before { animation: wisp-spin 6s linear infinite; }
    }
    [data-testid="entity-header"] .encore-text-headline-large, [data-testid="entityTitle"] {
      font-family: "Iowan Old Style", "Palatino", Georgia, serif !important; font-style: italic; letter-spacing: -0.01em;
    }
    """

    // MARK: Retrowave

    static let retrowave = """
    /* A neon grid floor and a sunset behind the main view. */
    #main-view { isolation: isolate; }
    #main-view::before {
      content: ""; position: absolute; inset: 0; z-index: 0; pointer-events: none;
      background:
        radial-gradient(ellipse 60% 35% at 50% 100%, rgba(255,43,214,0.35), transparent 70%),
        linear-gradient(to top, rgba(var(--spice-rgb-button-active),0.10), transparent 45%);
    }
    #main-view::after {
      content: ""; position: absolute; left: -50%; right: -50%; bottom: -10%; height: 45%; z-index: 0; pointer-events: none;
      background:
        repeating-linear-gradient(90deg, rgba(var(--spice-rgb-button-active),0.35) 0 1px, transparent 1px 48px),
        repeating-linear-gradient(0deg, rgba(var(--spice-rgb-button),0.35) 0 1px, transparent 1px 34px);
      transform: perspective(320px) rotateX(62deg); transform-origin: bottom;
      -webkit-mask: linear-gradient(to top, #000 10%, transparent 85%); mask: linear-gradient(to top, #000 10%, transparent 85%);
    }
    #main-view > * { position: relative; z-index: 1; }
    /* Chrome-and-neon headings. */
    #main-view h1, #main-view h2, [data-testid="entityTitle"] {
      font-family: "Futura", "Avenir Next Condensed", "Avenir Next", sans-serif !important;
      font-style: italic; font-weight: 800 !important; text-transform: uppercase; letter-spacing: 0.04em;
      background: linear-gradient(180deg, #fff 0%, var(--spice-button-active) 45%, var(--spice-button) 100%);
      -webkit-background-clip: text; background-clip: text; color: transparent !important;
      filter: drop-shadow(0 0 6px rgba(var(--spice-rgb-button),0.55));
    }
    #main-view h1 *, #main-view h2 *, [data-testid="entityTitle"] * { color: transparent !important; }
    /* Glowing buttons and player. */
    [data-testid="play-button"], [data-testid="control-button-playpause"] {
      filter: drop-shadow(0 0 8px rgba(var(--spice-rgb-button),0.8)) drop-shadow(0 0 2px rgba(var(--spice-rgb-button-active),0.9));
    }
    [data-testid="now-playing-bar"] { border-top: 1px solid rgba(var(--spice-rgb-button),0.55); box-shadow: 0 -6px 24px rgba(var(--spice-rgb-button),0.18); }
    #global-nav-bar { box-shadow: inset 0 -1px 0 rgba(var(--spice-rgb-button-active),0.35); }
    [data-testid="card-image"], [data-testid="entity-header"] img {
      box-shadow: 0 0 0 1px rgba(var(--spice-rgb-button-active),0.45), 0 0 18px rgba(var(--spice-rgb-button),0.35) !important;
    }
    /* Faint scan lines over the main view. */
    #main-view > :last-child::after {
      content: ""; position: absolute; inset: 0; pointer-events: none; z-index: 2;
      background: repeating-linear-gradient(to bottom, rgba(0,0,0,0.10) 0 1px, transparent 1px 3px);
    }
    """

    // MARK: Terminal

    static let terminal = """
    @keyframes wisp-blink { 50% { opacity: 0; } }
    body, body * { font-family: ui-monospace, "SF Mono", Menlo, monospace !important; letter-spacing: 0 !important; }
    body *, body *::before, body *::after { border-radius: 0 !important; }
    /* Boxes, like a TUI's panes. */
    #main-view, #Desktop_PanelContainer_Id, #Desktop_LeftSidebar_Id > *, [data-testid="now-playing-bar"] {
      outline: 1px solid var(--spice-misc); outline-offset: -1px;
    }
    #main-view:focus-within, #Desktop_LeftSidebar_Id > *:focus-within { outline-color: var(--spice-button); }
    #main-view h1, #main-view h2 { text-transform: lowercase; font-weight: 700 !important; }
    #main-view h2::before { content: "> "; color: var(--spice-button); }
    [data-testid="entity-header"] h1::after {
      content: "█"; color: var(--spice-button); margin-inline-start: 0.15em; font-weight: 400;
    }
    @media (prefers-reduced-motion: no-preference) {
      [data-testid="entity-header"] h1::after { animation: wisp-blink 1.1s steps(1) infinite; }
    }
    /* Covers in phosphor green. */
    #main-view img, #Desktop_PanelContainer_Id img, #Desktop_LeftSidebar_Id img, [data-testid="now-playing-widget-v2"] img {
      filter: grayscale(1) sepia(1) hue-rotate(70deg) saturate(2.6) contrast(1.15) brightness(0.8) !important;
    }
    [data-testid="tracklist-row"]:hover, [data-testid="tracklist-row"][aria-selected="true"] {
      box-shadow: inset 2px 0 0 var(--spice-button);
    }
    [data-testid="play-button"] { box-shadow: 0 0 0 1px var(--spice-button) !important; }
    ::selection { background-color: var(--spice-button) !important; color: var(--spice-main) !important; }
    """

    // MARK: Floating

    static let floating = """
    /* More air between panels, and each one floats. */
    [data-testid="root"] > div:has(> #global-nav-bar) { --panel-gap: 12px !important; }
    #main-view, #Desktop_PanelContainer_Id, #Desktop_LeftSidebar_Id > * {
      border-radius: 18px !important; overflow: hidden;
      box-shadow: 0 10px 34px rgba(0,0,0,0.45), inset 0 0 0 1px rgba(var(--spice-rgb-text),0.06) !important;
    }
    [data-testid="now-playing-bar"] {
      border-radius: 20px !important; background: var(--spice-main-elevated) !important; padding-inline: 10px;
      box-shadow: 0 10px 34px rgba(0,0,0,0.5), inset 0 0 0 1px rgba(var(--spice-rgb-text),0.07) !important;
    }
    #global-nav-bar [data-testid="search-input"], #global-nav-bar [data-testid="home-button"] {
      box-shadow: inset 0 0 0 1px rgba(var(--spice-rgb-text),0.08);
    }
    /* Rounder covers, and cards that lift when you point at them. Card art keeps Spotify's own corners, since
       artists are circles and nothing stable tells them apart. */
    [data-testid="cover-art-image"], [data-testid="entity-header"] img { border-radius: 12px !important; }
    @media (prefers-reduced-motion: no-preference) {
      [data-testid="card-image"] { transition: transform 0.25s ease, box-shadow 0.25s ease; }
      [role="group"]:hover [data-testid="card-image"] { transform: translateY(-4px); box-shadow: 0 12px 26px rgba(0,0,0,0.5); }
    }
    [data-testid="play-button"] { box-shadow: 0 6px 18px rgba(var(--spice-rgb-button),0.45) !important; }
    """
}
