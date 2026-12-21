import Foundation

/// User choices shared by windows. Grants and activity never enter these saved settings.
public struct PrivacyPreferences: Codable, Sendable, Equatable {
    public var receipts = true
    public var clipboardAlerts = true
    public var logsExtensions = false
    public var protectedSites: Set<String> = []
    fileprivate var everyday: Everyday?
    public var strict: Bool { everyday != nil }
    public init() {}

    fileprivate struct Everyday: Codable, Sendable, Equatable {
        let shields: ShieldsLevel
        let cookies, links, gpc, https, fraud, suggestions: Bool
        let prefetch: PrefetchLevel
    }

    public static func site(_ input: String) -> String? {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains("*"),
              let url = URL(string: text.contains("://") ? text : "https://" + text),
              ["https", "http"].contains(url.scheme?.lowercased()), url.user == nil, url.password == nil,
              let host = url.host?.lowercased(), !host.isEmpty, !host.contains("%"), !host.hasPrefix("."),
              !host.contains("..") else { return nil }
        return host.hasSuffix(".") ? String(host.dropLast()) : host
    }

    public func protects(_ url: URL?) -> Bool {
        guard !protectedSites.isEmpty, var host = url?.host?.lowercased() else { return false }
        if host.hasSuffix(".") { host.removeLast() }
        return protectedSites.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    #if !STOCK_WISP
    /// WebKit's opaque back list can include a protected page even after leaving it.
    public func forRewind(_ window: WindowSnapshot) -> WindowSnapshot {
        guard !protectedSites.isEmpty else { return window }
        return window.removingTabs { protects($0.url) }.mappingTabs { tab in
            var copy = tab
            copy.interactionState = nil
            return copy
        }
    }
    #endif
}

#if !STOCK_WISP
extension BrowserSettings {
    /// Restore the user's own settings when leaving Strict, even across app restarts.
    public mutating func setStrictPrivacy(_ enabled: Bool) {
        guard enabled != privacy.strict else { return }
        if let old = privacy.everyday {
            shieldsLevel = old.shields
            hideCookieBanners = old.cookies
            cleanLinks = old.links
            globalPrivacyControl = old.gpc
            httpsOnly = old.https
            fraudWarnings = old.fraud
            searchSuggestionsEnabled = old.suggestions
            prefetch = old.prefetch
            privacy.everyday = nil
        } else {
            privacy.everyday = .init(shields: shieldsLevel, cookies: hideCookieBanners, links: cleanLinks,
                                      gpc: globalPrivacyControl, https: httpsOnly, fraud: fraudWarnings,
                                      suggestions: searchSuggestionsEnabled, prefetch: prefetch)
            shieldsLevel = .strict
            hideCookieBanners = true
            cleanLinks = true
            globalPrivacyControl = true
            httpsOnly = true
            fraudWarnings = true
            searchSuggestionsEnabled = false
            prefetch = .off
        }
    }
}
#endif
