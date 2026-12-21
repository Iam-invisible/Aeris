import WebKit

/// "Connect early": when the pointer rests on a link to another site for 80 ms, add a
/// `<link rel=preconnect>` for that site's origin. WebKit then does DNS, TCP and TLS in the background,
/// so the click skips that round-trip wait (often 100–300 ms).
///
/// The script runs in our own content world, so pages can't see or interfere with it. It caps itself
/// at 8 origins per page and never preconnects to the page's own origin (already connected).
public enum PreconnectScript {
    public static let name = "wisp.preconnect"

    @MainActor
    public static func make() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient)
    }

    static let source = """
    (() => {
      if (window.__wispPreconnect) return;
      window.__wispPreconnect = true;
      const seen = new Set([location.origin]);
      let timer = null;
      const hint = (origin) => {
        if (seen.has(origin) || seen.size > 8) return;
        seen.add(origin);
        const link = document.createElement('link');
        link.rel = 'preconnect';
        link.href = origin;
        (document.head || document.documentElement).appendChild(link);
      };
      document.addEventListener('mouseover', (event) => {
        const anchor = event.target && event.target.closest ? event.target.closest('a[href]') : null;
        clearTimeout(timer);
        if (!anchor) return;
        timer = setTimeout(() => {
          try {
            const url = new URL(anchor.href, location.href);
            if (url.protocol === 'https:' || url.protocol === 'http:') hint(url.origin);
          } catch (_) {}
        }, 80);
      }, { passive: true, capture: true });
    })();
    """
}
