import AppKit

/// Where links that leave the web app go: Wisp if it's installed, otherwise the default browser.
@MainActor
enum WebAppLinks {
    static let browserBundleID = "com.wisp.browser"

    static func openInBrowser(_ url: URL) {
        let workspace = NSWorkspace.shared
        if let wisp = workspace.urlForApplication(withBundleIdentifier: browserBundleID) {
            workspace.open([url], withApplicationAt: wisp, configuration: NSWorkspace.OpenConfiguration())
        } else {
            workspace.open(url)
        }
    }
}
