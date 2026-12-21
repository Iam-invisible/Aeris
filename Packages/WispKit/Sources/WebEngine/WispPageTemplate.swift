import Foundation

/// The pages Wisp shows inside the web view itself (can't open a page, not secure, a blocked site): one layout in
/// the brand's look, so they read as Wisp's and not as a bare system page.
///
/// Why: these were plain centered text with a purple button, unlike anything else in Wisp. Now they share the
/// brand: expanded type for the heading, rounded type for the line under it, a black-or-white capsule button,
/// quiet underlined links, and a few faint wind lines behind (`WispStreamlines`'s motif) that drift in once.
/// Plain HTML and CSS, nothing loaded from outside; motion stops under `prefers-reduced-motion`.
enum WispPageTemplate {
    /// A full page. `title` and `heading` are plain text (escaped here); `body` and `actions` are HTML the caller
    /// has already escaped.
    static func page(title: String, heading: String, body: String, actions: String = "", mark: String? = nil) -> String {
        """
        <!doctype html><html><head><meta charset="utf-8"><meta name="color-scheme" content="light dark">
        <title>\(title.htmlEscaped)</title>
        <style>\(css)</style></head><body>
        \(windLines)
        <main class="box">
          <div class="mark" aria-hidden="true">\(mark.map(\.htmlEscaped) ?? wing)</div>
          <h1>\(heading.htmlEscaped)</h1>
          \(body)
          <div class="actions">\(actions)</div>
        </main>
        </body></html>
        """
    }

    /// Inline artwork keeps the default mark available even on offline pages.
    private static let wing = """
    <svg width="44" height="44" viewBox="0 0 1024 1024" fill="url(#feather)" stroke="white" stroke-width="3">
      <defs>
        <linearGradient id="air" x2="0" y2="1"><stop stop-color="#579fde"/><stop offset="1" stop-color="#abe2ff"/></linearGradient>
        <linearGradient id="feather" x2="0" y2="1"><stop stop-color="white"/><stop offset="1" stop-color="#c5c5c5"/></linearGradient>
      </defs>
      <rect width="1024" height="1024" rx="230" fill="url(#air)" stroke="none"/>
      <path d="M 241 692 C 474 704 634 727 795 630 C 697 791 474 847 295 817 Z"/>
      <path d="M 240 653 C 413 616 655 580 858 447 C 792 653 512 741 273 766 Z"/>
      <path d="M 228 617 C 422 520 630 459 821 258 C 788 505 519 635 257 714 Z"/>
      <path d="M 202 575 C 336 409 543 348 692 114 C 685 363 508 541 271 667 Z"/>
      <path d="M 357 860 C 105 783 95 561 299 437 C 424 361 549 292 692 114 C 664 289 494 377 374 519 C 281 629 275 733 357 860 Z"/>
    </svg>
    """

    /// Faint wind lines across the page, behind everything.
    private static let windLines = """
    <svg class="wind" viewBox="0 0 1200 800" preserveAspectRatio="none" aria-hidden="true" fill="none" stroke="currentColor" stroke-linecap="round">
      <path d="M-40 250 C 200 180, 420 330, 640 250 S 1000 170, 1240 240" stroke-width="1.4"/>
      <path d="M-40 330 C 260 270, 470 400, 720 330 S 1050 260, 1240 320" stroke-width="1.1" opacity=".75"/>
      <path d="M-40 470 C 180 420, 400 540, 660 470 S 980 400, 1240 460" stroke-width="1.2" opacity=".6"/>
      <path d="M-40 560 C 240 520, 520 610, 780 555 S 1080 500, 1240 550" stroke-width=".9" opacity=".45"/>
    </svg>
    """

    private static let css = """
    :root { --ink: #0b0b0c; --paper: #fbfbfa; --muted: #6b6b70; --line: rgba(11,11,12,.07); }
    @media (prefers-color-scheme: dark) { :root { --ink: #f6f6f6; --paper: #111112; --muted: #a2a2a7; --line: rgba(246,246,246,.07); } }
    html, body { height: 100%; margin: 0; }
    body { display: flex; align-items: center; justify-content: center; background: var(--paper); color: var(--muted);
      font: 15px/1.5 ui-rounded, -apple-system, system-ui, sans-serif; overflow: hidden; }
    .wind { position: fixed; inset: 0; width: 100%; height: 100%; color: var(--ink); opacity: .07;
      animation: drift 1.6s cubic-bezier(.2,.7,.2,1) both; pointer-events: none; }
    .box { position: relative; max-width: 440px; text-align: center; padding: 28px; animation: rise .6s ease-out both; }
    .mark { color: var(--ink); margin-bottom: 14px; font-size: 34px; line-height: 1; }
    h1 { font: 600 22px/1.25 -apple-system, system-ui, sans-serif; font-stretch: 125%; letter-spacing: -.005em;
      color: var(--ink); margin: 0 0 8px; }
    p { margin: 0 0 6px; }
    b { color: var(--ink); font-weight: 600; }
    .actions { margin-top: 20px; display: flex; flex-direction: column; align-items: center; gap: 14px; }
    button { font: 600 14px -apple-system, system-ui, sans-serif; padding: 9px 22px; border-radius: 999px; border: 0;
      background: var(--ink); color: var(--paper); cursor: pointer; transition: transform .12s, opacity .12s; }
    button:hover { opacity: .88; } button:active { transform: scale(.98); }
    button:focus-visible, a:focus-visible { outline: 2px solid var(--ink); outline-offset: 3px; }
    a { color: var(--muted); font-size: 13px; text-decoration: underline; text-decoration-color: rgba(127,127,127,.4);
      text-underline-offset: .2em; }
    a:hover { color: var(--ink); text-decoration-color: currentColor; }
    @keyframes rise { from { opacity: 0; transform: translateY(6px); } to { opacity: 1; transform: none; } }
    @keyframes drift { from { opacity: 0; transform: translateX(-3%); } to { opacity: .07; transform: none; } }
    @media (prefers-reduced-motion: reduce) { .box, .wind { animation: none; } }
    """
}
