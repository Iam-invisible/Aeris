import BrowserCore
import Foundation
import WebKit

/// Reads what Cite this page and the due-date catcher need from a page, on demand, in Wisp's own content world.
/// Nothing is installed in pages.
@MainActor
public enum CourseworkPage {
    static let world = WKContentWorld.world(name: "wisp.coursework")

    /// The page's `<meta>` tags, JSON-LD, a visible byline and date, and its title.
    public static func metadata(of webView: WKWebView) async -> PageMetadata? {
        guard let url = webView.url else { return nil }
        let script = """
        const meta = {};
        for (const m of document.querySelectorAll("meta[content]")) {
          const key = (m.getAttribute("name") || m.getAttribute("property") || m.getAttribute("itemprop") || "").toLowerCase();
          if (!key) continue;
          (meta[key] = meta[key] || []).push(m.getAttribute("content"));
        }
        const jsonLD = [...document.querySelectorAll('script[type="application/ld+json"]')]
          .map(s => s.textContent).filter(t => t && t.length < 200000).slice(0, 10);
        const pick = selector => { const el = document.querySelector(selector); return el ? (el.innerText || el.textContent || "").trim() : null; };
        let byline = pick('[rel="author"], .byline, .author-name, [itemprop="author"] [itemprop="name"], [itemprop="author"], .author');
        if (byline && byline.length > 120) byline = null;
        const timeEl = document.querySelector("article time[datetime], time[datetime]");
        return { meta, jsonLD, byline, time: timeEl ? timeEl.getAttribute("datetime") : null, title: document.title || "" };
        """
        guard let value = try? await webView.callAsyncJavaScript(script, contentWorld: world),
              let dict = value as? [String: Any] else { return nil }
        var meta: [String: [String]] = [:]
        for (key, values) in dict["meta"] as? [String: Any] ?? [:] {
            meta[key] = (values as? [Any])?.compactMap { $0 as? String }
        }
        return PageMetadata(meta: meta, jsonLD: dict["jsonLD"] as? [String] ?? [], byline: dict["byline"] as? String,
                            time: dict["time"] as? String, title: dict["title"] as? String ?? "", url: url)
    }

    /// The page's visible text, line by line, for finding due dates.
    public static func text(of webView: WKWebView) async -> String? {
        let value = try? await webView.callAsyncJavaScript(
            "return (document.body && document.body.innerText || '').slice(0, 300000)", contentWorld: world)
        return value as? String
    }
}
