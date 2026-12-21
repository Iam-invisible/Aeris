import BrowserCore
import Foundation
import WebKit

/// Puts the page styles and filter that are on into pages. One small script carries every sheet, keyed by site
/// (`ModStylesheets`); at document start the page adds the ones for its host in a `<style>`. It runs in its own
/// content world, main frame only, and isn't installed at all while no page mod is on.
@MainActor
public enum ModScript {
    static let world = WKContentWorld.world(name: "WispMods")
    /// The `WebProfile.setFeatureScript` name.
    public static let scriptName = "wisp.mods"
    static let styleID = "wisp-mods-style"

    /// The user script for every page, or nil when no page mod is on.
    public static func userScript(sheets: [String: String]) -> WKUserScript? {
        guard !sheets.isEmpty, let json = jsonString(sheets) else { return nil }
        let source = ";(() => { \(applyFunction) apply(\(json)); })();"
        return WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world)
    }

    /// Brings an open page up to date right away (an empty map takes the mods' style out).
    public static func update(_ webView: WKWebView, sheets: [String: String]) async {
        guard let json = jsonString(sheets) else { return }
        _ = try? await webView.evaluateJavaScript("(() => { \(applyFunction) apply(\(json)); return true })()",
                                                  in: nil, contentWorld: world)
    }

    /// Picks this host's sheets (every-site first, then each site that covers the host, as `ModStylesheets.css`
    /// does) and adds or replaces the style element. At document start there may be no `<head>` yet, so it goes
    /// on the root element, which pages don't replace.
    private static let applyFunction = """
    const apply = (sheets) => {
      const host = location.hostname.toLowerCase().replace(/^www\\./, "");
      const parts = [];
      if (sheets["\(ModStylesheets.everySite)"]) parts.push(sheets["\(ModStylesheets.everySite)"]);
      for (const site of Object.keys(sheets).sort()) {
        if (site !== "\(ModStylesheets.everySite)" && (host === site || host.endsWith("." + site))) parts.push(sheets[site]);
      }
      const css = parts.join("\\n");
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
