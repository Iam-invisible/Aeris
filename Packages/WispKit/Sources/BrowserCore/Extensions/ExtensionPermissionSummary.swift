import Foundation

/// Plain-language lines for what an extension asks to do, shown before installing it (like Chrome's
/// "It can: Read and change all your data on all websites"). Permissions with no real privacy impact
/// ("storage", "alarms") aren't listed.
public enum ExtensionPermissionSummary {
    public static func lines(permissions: Set<String>, sitePatterns: Set<String>) -> [String] {
        var lines: [String] = []
        if let sites = siteLine(sitePatterns) { lines.append(sites) }
        for (permission, line) in permissionLines where permissions.contains(permission) && !lines.contains(line) {
            lines.append(line)
        }
        return lines
    }

    /// Ordered roughly by how much they matter.
    private static let permissionLines: [(String, String)] = [
        ("debugger", "Access the page debugger"),
        ("history", "Read and change your browsing history"),
        ("tabs", "Read your browsing history"),
        ("webNavigation", "Read your browsing history"),
        ("bookmarks", "Read and change your bookmarks"),
        ("cookies", "Read and change your cookies"),
        ("clipboardRead", "Read what you copy and paste"),
        ("clipboardWrite", "Change what you copy and paste"),
        ("downloads", "Manage your downloads"),
        ("nativeMessaging", "Talk to apps on your Mac"),
        ("geolocation", "Know your location"),
        ("declarativeNetRequest", "Block content on any page"),
        ("declarativeNetRequestWithHostAccess", "Block content on pages it can access"),
        ("notifications", "Show notifications"),
        ("management", "Manage your other extensions"),
        ("privacy", "Change privacy settings"),
        ("proxy", "Change your network proxy"),
        ("topSites", "See your most visited sites"),
    ]

    /// "All websites", a short list of sites, or a count.
    static func siteLine(_ patterns: Set<String>) -> String? {
        var hosts: Set<String> = []
        for pattern in patterns {
            if pattern == "<all_urls>" { return "Read and change all your data on all websites" }
            guard let schemeEnd = pattern.range(of: "://") else { continue }
            let rest = pattern[schemeEnd.upperBound...]
            let host = String(rest.prefix { $0 != "/" })
            if host == "*" || host.isEmpty { return "Read and change all your data on all websites" }
            if pattern.hasPrefix("file") { continue }
            hosts.insert(host.hasPrefix("*.") ? String(host.dropFirst(2)) : host)
        }
        guard !hosts.isEmpty else { return nil }
        let sorted = hosts.sorted()
        if sorted.count <= 3 { return "Read and change your data on " + list(sorted) }
        return "Read and change your data on \(sorted.count) websites, including \(list(Array(sorted.prefix(2))))"
    }

    private static func list(_ items: [String]) -> String {
        switch items.count {
        case 0: ""
        case 1: items[0]
        default: items.dropLast().joined(separator: ", ") + " and " + items.last!
        }
    }
}
