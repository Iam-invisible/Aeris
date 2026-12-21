import WebKit

/// Global Privacy Control: tells sites not to sell or share your data. Some places (California, for one)
/// legally require many sites to honor it.
///
/// On macOS 27 WebKit does it all: the `Sec-GPC: 1` header on every request and `navigator.globalPrivacyControl`.
/// Before that there's no public way to add a header to every request, so a page script sets only the
/// `navigator` value. That reaches consent tools that run in the page, but not servers that read the header.
public enum GlobalPrivacyControl {
    /// WebKit sends the signal itself. Also needs Xcode 27's SDK; a build from an older one uses the script.
    public static var isBuiltIn: Bool {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { return true }
        #endif
        return false
    }

    /// Turns WebKit's own signal on or off for a page load. Does nothing where WebKit doesn't have it.
    @MainActor
    static func apply(_ on: Bool, to preferences: WKWebpagePreferences) {
        #if compiler(>=6.4)
        if #available(macOS 27.0, *) { preferences.globalPrivacyControlEnabled = on }
        #endif
    }

    /// The fallback: the page's own world (sites read it there), every frame, before the page's scripts run.
    @MainActor
    static func userScript() -> WKUserScript {
        WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: false, in: .page)
    }

    /// A read-only getter on the prototype, the shape the specification gives it.
    static let source = """
    (() => {
      if ('globalPrivacyControl' in Navigator.prototype) return;
      Object.defineProperty(Navigator.prototype, 'globalPrivacyControl',
                            { get: () => true, enumerable: true, configurable: true });
    })();
    """
}
