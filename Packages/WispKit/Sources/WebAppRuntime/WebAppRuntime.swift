import AppKit
import BrowserCore

/// The code inside every web app Wisp makes. Wisp copies its small runner app (built from this module) into
/// ~/Applications/Wisp Apps for each web app and writes the site into the copy's Info.plist, so each one
/// is its own app: its own Dock icon and badge, its own window, and its own cookies and storage. It doesn't
/// share Wisp's settings or data.
public enum WebAppRuntime {
    /// Info.plist keys Wisp writes into each copy.
    public static let urlKey = "WispWebAppURL"
    public static let idKey = "WispWebAppID"

    @MainActor
    public static func run() {
        let app = NSApplication.shared
        let info = Bundle.main.infoDictionary ?? [:]
        let name = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String) ?? "Web App"
        let controller = WebAppController(name: name,
                                          startURL: (info[urlKey] as? String).flatMap(URL.init(string:)))
        app.delegate = controller
        app.setActivationPolicy(.regular)
        withExtendedLifetime(controller) {
            app.run()
        }
    }
}
