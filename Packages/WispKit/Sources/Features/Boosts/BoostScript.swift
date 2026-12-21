import BrowserCore
import Foundation
import WebKit

/// Puts each site's boost (a stylesheet) into its pages. One small script carries every boost's CSS, keyed by
/// site; at document start it picks the most specific match for the page and adds a `<style>`. It runs in
/// its own content world, main frame only, and isn't installed at all while there are no boosts.
@MainActor
public enum BoostScript {
    static let world = WKContentWorld.world(name: "WispBoosts")
    /// The `WebProfile.setFeatureScript` name.
    public static let scriptName = "wisp.boosts"
    static let styleID = "wisp-boost-style"

    /// The user script for every page, or nil when no boost changes anything.
    public static func userScript(boosts: [Boost]) -> WKUserScript? {
        var sheets: [String: String] = [:]
        for boost in boosts where boost.isEnabled {
            let css = BoostCSS.stylesheet(for: boost)
            if !css.isEmpty { sheets[boost.site] = css }
        }
        guard !sheets.isEmpty, let json = jsonString(sheets) else { return nil }
        let source = """
        ;(() => {
          const sheets = \(json);
          const host = location.hostname.toLowerCase().replace(/^www\\./, "");
          let best = null;
          for (const site in sheets) {
            if ((host === site || host.endsWith("." + site)) && (!best || site.length > best.length)) best = site;
          }
          if (!best) return;
          \(applyFunction)
          apply(sheets[best]);
        })();
        """
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world)
    }

    /// Replaces the boost on an open page right away (an empty string removes it).
    public static func update(_ webView: WKWebView, css: String) async {
        guard let json = jsonString(css) else { return }
        _ = try? await webView.evaluateJavaScript("(() => { \(applyFunction) apply(\(json)); return true })()",
                                                  in: nil, contentWorld: world)
    }

    /// Adds or replaces the style element. At document start there may be no `<head>` yet, so it goes on
    /// the root element, which pages don't replace.
    private static let applyFunction = """
    const apply = (css) => {
      let style = document.getElementById("\(styleID)");
      if (!css) { if (style) style.remove(); return; }
      if (!style) {
        style = document.createElement("style");
        style.id = "\(styleID)";
        (document.head || document.documentElement).appendChild(style);
      }
      style.textContent = css;
    };
    """

    private static func jsonString<T: Encodable>(_ value: T) -> String? {
        (try? JSONEncoder().encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }
}
