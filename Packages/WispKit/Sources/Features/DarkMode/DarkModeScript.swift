import BrowserCore
import Foundation
import WebKit

/// Makes websites dark with the Dark Reader engine (MIT). The engine (~360 KB) is only injected while dark pages
/// are in effect (On, or following a Mac that's in dark mode; the Shell decides), runs in its own content world,
/// and only in the main frame (iframes stay as they are, which keeps the cost to one parse per page).
@MainActor
public enum DarkModeScript {
    static let world = WKContentWorld.world(name: "WispDarkMode")
    /// The `WebProfile.setFeatureScript` name.
    public static let scriptName = "wisp.darkMode"

    /// The user script for every page, or nil when dark mode is off.
    public static func userScript(mode: DarkPagesMode, offSites: Set<String>) -> WKUserScript? {
        guard mode != .off, let source = engineSource else { return nil }
        return WKUserScript(source: loader(engine: source) + apply(mode: mode, offSites: offSites),
                            injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world)
    }

    /// Brings an open page in line with the settings: loads the engine if it isn't there yet (unless
    /// `loadsEngine` is false, for when the page doesn't need it now), then turns dark mode on or off for the
    /// page's site.
    public static func update(_ webView: WKWebView, mode: DarkPagesMode, offSites: Set<String>,
                              loadsEngine: Bool = true) async {
        if mode == .off {
            _ = try? await webView.evaluateJavaScript("globalThis.DarkReader && DarkReader.disable(); true",
                                                      in: nil, contentWorld: world)
            return
        }
        let script: String
        if loadsEngine {
            guard let source = engineSource else { return }
            script = loader(engine: source) + apply(mode: mode, offSites: offSites)
        } else {
            script = "if (globalThis.DarkReader) {\n\(apply(mode: mode, offSites: offSites))\n}"
        }
        _ = try? await webView.evaluateJavaScript(script + "\n;true", in: nil, contentWorld: world)
    }

    /// Defines `DarkReader` in dark mode's world once per page.
    static func loader(engine: String) -> String {
        "if (!globalThis.DarkReader) {\n\(engine)\n}\n"
    }

    /// Turns the engine on or off for this page. `withSystem` follows the page's `prefers-color-scheme`,
    /// which WebKit takes from Wisp's appearance, and switches live.
    static func apply(mode: DarkPagesMode, offSites: Set<String>) -> String {
        let sites = (try? JSONEncoder().encode(offSites.sorted())).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return """
        ;(() => {
          const off = \(sites);
          const host = location.hostname.toLowerCase();
          DarkReader.auto(false);
          DarkReader.disable();
          if (!host || off.some(s => host === s || host.endsWith("." + s))) return;
          DarkReader.setFetchMethod(window.fetch);
          const theme = { brightness: 100, contrast: 100, sepia: 0 };
          \(mode == .withSystem ? "DarkReader.auto(theme);" : "DarkReader.enable(theme);")
        })();
        """
    }

    static let engineSource: String? = {
        guard let url = Bundle.module.url(forResource: "darkreader", withExtension: "js") else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }()
}
