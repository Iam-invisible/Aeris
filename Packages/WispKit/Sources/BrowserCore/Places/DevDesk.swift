import Foundation

/// What a Dev place's start page shows: local servers you've opened, repos you've been in, and docs you've read,
/// all picked out of recent history.
///
/// Why: a dev's new tab should get them back to work in one click ("localhost:5173", "that PR", "the MDN page").
/// It's derived from history Wisp already keeps (one query when the start page appears), so it costs nothing
/// else and never scans ports or touches the network.
public struct DevDesk: Equatable, Sendable {
    public struct Item: Equatable, Sendable, Identifiable {
        public var url: URL
        /// "localhost:3000", "owner/repo", or the page title.
        public var title: String
        /// "2 h ago", "github.com", "MDN".
        public var detail: String
        public var id: String { url.absoluteString }

        public init(url: URL, title: String, detail: String) {
            self.url = url
            self.title = title
            self.detail = detail
        }
    }

    public var servers: [Item]
    public var repos: [Item]
    public var docs: [Item]

    public var isEmpty: Bool { servers.isEmpty && repos.isEmpty && docs.isEmpty }

    public init(servers: [Item] = [], repos: [Item] = [], docs: [Item] = []) {
        self.servers = servers
        self.repos = repos
        self.docs = docs
    }

    /// Picks the desk out of history entries (any order). Each list is newest first, without duplicates.
    public static func from(_ entries: [HistoryEntry], now: Date = .now, limit: Int = 3) -> DevDesk {
        let sorted = entries.sorted { $0.lastVisit > $1.lastVisit }
        var desk = DevDesk()
        var seen = Set<String>()
        for entry in sorted {
            let url = entry.url
            if ToolSuggester.isLocalDevSite(url), desk.servers.count < limit, let key = serverKey(url), seen.insert("s" + key).inserted {
                desk.servers.append(Item(url: serverRoot(url) ?? url, title: key, detail: ago(entry.lastVisit, now: now)))
            } else if let repo = repo(url), desk.repos.count < limit, seen.insert("r" + repo.lowercased()).inserted {
                desk.repos.append(Item(url: repoURL(url, repo) ?? url, title: repo, detail: ago(entry.lastVisit, now: now)))
            } else if let site = docsSite(url), desk.docs.count < limit, seen.insert("d" + url.absoluteString).inserted {
                let title = entry.title.isEmpty ? url.absoluteString : cleanTitle(entry.title)
                desk.docs.append(Item(url: url, title: title, detail: site))
            }
            if desk.servers.count >= limit, desk.repos.count >= limit, desk.docs.count >= limit { break }
        }
        return desk
    }

    /// "localhost:3000" (host and port, the way people say it).
    static func serverKey(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased() else { return nil }
        return url.port.map { "\(host):\($0)" } ?? host
    }

    static func serverRoot(_ url: URL) -> URL? {
        var parts = URLComponents()
        parts.scheme = url.scheme
        parts.host = url.host()
        parts.port = url.port
        parts.path = "/"
        return parts.url
    }

    /// "owner/repo" for GitHub, GitLab, Bitbucket and Codeberg pages, skipping their own pages (settings, …).
    static func repo(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased().replacingOccurrences(of: "www.", with: ""),
              ["github.com", "gitlab.com", "bitbucket.org", "codeberg.org"].contains(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        guard parts.count >= 2 else { return nil }
        let reserved: Set<String> = ["settings", "notifications", "explore", "marketplace", "orgs", "login", "search",
                                     "topics", "trending", "sponsors", "features", "pricing", "about", "new",
                                     "dashboard", "users", "pulls", "issues", "codespaces", "collections", "-"]
        guard !reserved.contains(parts[0].lowercased()) else { return nil }
        return "\(parts[0])/\(parts[1])"
    }

    static func repoURL(_ url: URL, _ repo: String) -> URL? {
        guard let host = url.host() else { return nil }
        return URL(string: "https://\(host)/\(repo)")
    }

    /// The docs site's short name, for pages worth getting back to.
    static func docsSite(_ url: URL) -> String? {
        guard let host = url.host()?.lowercased().replacingOccurrences(of: "www.", with: "") else { return nil }
        let known: [(String, String)] = [("developer.mozilla.org", "MDN"), ("stackoverflow.com", "Stack Overflow"),
                                         ("developer.apple.com", "Apple Developer"), ("docs.python.org", "Python"),
                                         ("doc.rust-lang.org", "Rust"), ("go.dev", "Go"), ("react.dev", "React"),
                                         ("nodejs.org", "Node.js"), ("npmjs.com", "npm"), ("swift.org", "Swift"),
                                         ("kotlinlang.org", "Kotlin"), ("vuejs.org", "Vue"), ("svelte.dev", "Svelte"),
                                         ("nextjs.org", "Next.js"), ("tailwindcss.com", "Tailwind"),
                                         ("typescriptlang.org", "TypeScript"), ("w3schools.com", "W3Schools"),
                                         ("geeksforgeeks.org", "GeeksforGeeks"), ("learn.microsoft.com", "Microsoft Learn")]
        if let match = known.first(where: { host == $0.0 || host.hasSuffix("." + $0.0) }) {
            // Search pages and home pages aren't worth a card.
            return url.path.count > 1 && !url.path.contains("/search") ? match.1 : nil
        }
        if host.hasPrefix("docs.") || host.hasPrefix("developer.") || host.hasPrefix("devdocs.") {
            return url.path.count > 1 ? host : nil
        }
        return nil
    }

    /// Drops the site's name from a page title ("Array.prototype.at() - JavaScript | MDN" → "Array.prototype.at()").
    static func cleanTitle(_ title: String) -> String {
        let first = [" | ", " - ", " — ", " · "].compactMap { title.range(of: $0) }.min { $0.lowerBound < $1.lowerBound }
        guard let first else { return title }
        let head = String(title[..<first.lowerBound])
        return head.count >= 4 ? head : title
    }

    /// "just now", "5 min ago", "2 h ago", "3 d ago".
    public static func ago(_ date: Date, now: Date) -> String {
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return "just now"
        case ..<3600: return "\(Int(seconds / 60)) min ago"
        case ..<86_400: return "\(Int(seconds / 3600)) h ago"
        default: return "\(Int(seconds / 86_400)) d ago"
        }
    }
}
