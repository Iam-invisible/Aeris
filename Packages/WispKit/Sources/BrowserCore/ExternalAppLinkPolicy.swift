import Foundation

/// Restoring a page is never permission to open an app. Check the resolved handler too,
/// since a custom scheme can be registered to a browser under a different name.
public enum ExternalAppLinkPolicy {
    public static func mayAsk(for url: URL, linkActivated: Bool, mainFrame: Bool,
                              visible: Bool, restoring: Bool) -> Bool {
        guard linkActivated, mainFrame, visible, !restoring,
              let scheme = url.scheme?.lowercased() else { return false }
        return !scheme.contains("safari") && !scheme.hasPrefix("x-webkit-")
    }

    public static func allowsHandler(bundleID: String?, appName: String) -> Bool {
        guard let id = bundleID?.lowercased(), !id.isEmpty else { return false }
        return id != "com.wisp.browser" && !id.hasPrefix("com.apple.safari")
            && !appName.lowercased().hasPrefix("safari")
    }
}
