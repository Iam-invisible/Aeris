import Foundation

/// Where links from other apps (Mail, Slack, …) open when no rule matches.
public enum ExternalLinkTarget: String, Codable, CaseIterable, Sendable, Identifiable {
    /// A new tab in the frontmost window's current Space.
    case newTab
    /// A small separate window you can glance at and close, or move into a tab (like Arc's Little Arc).
    case miniWindow

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .newTab: "In a new tab"
        case .miniWindow: "In a mini window"
        }
    }
}

/// "Links to this site open in that Space", e.g. github.com → Work.
public struct LinkRoutingRule: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// A host without "www." ("github.com"). Covers subdomains.
    public var host: String
    public var spaceID: UUID

    public init(id: UUID = UUID(), host: String, spaceID: UUID) {
        self.id = id
        self.host = host
        self.spaceID = spaceID
    }

    /// What the user typed ("https://www.GitHub.com/foo", "github.com") as a host, or nil if it isn't one.
    public static func normalizedHost(_ input: String) -> String? {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }
        if !text.contains("://") { text = "https://" + text }
        guard var host = URL(string: text)?.host(), !host.isEmpty, host.contains(".") || host == "localhost" else {
            return nil
        }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        return host
    }

    func matches(_ host: String) -> Bool {
        host == self.host || host.hasSuffix("." + self.host)
    }
}

/// Where a link from another app should open.
public enum LinkDestination: Equatable, Sendable {
    case newTab(spaceID: UUID?)
    case miniWindow
}

/// Decides where links from other apps go. Pure, so it's unit-tested.
public enum LinkRouter {
    /// A matching rule wins (the most specific host first) if its Space still exists; otherwise the default.
    public static func destination(for url: URL, rules: [LinkRoutingRule], spaces: [Space],
                                   defaultTarget: ExternalLinkTarget) -> LinkDestination {
        let fallback: LinkDestination = defaultTarget == .miniWindow ? .miniWindow : .newTab(spaceID: nil)
        guard var host = url.host()?.lowercased(), ["http", "https"].contains(url.scheme?.lowercased()) else {
            return fallback
        }
        if host.hasPrefix("www.") { host.removeFirst(4) }
        let known = Set(spaces.map(\.id))
        let rule = rules.filter { known.contains($0.spaceID) && $0.matches(host) }.max { $0.host.count < $1.host.count }
        return rule.map { .newTab(spaceID: $0.spaceID) } ?? fallback
    }
}
