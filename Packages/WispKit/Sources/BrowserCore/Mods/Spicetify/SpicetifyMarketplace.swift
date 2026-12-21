import Foundation

/// Where Spicetify's Marketplace keeps its catalog, and how to read it: the CSS snippets, the official themes, the
/// community themes (GitHub repos tagged `spicetify-themes`, each with a `manifest.json`), the blocklist, and the class
/// map. Wisp reads the same sources the Marketplace app does, when someone opens the Spotify themes page, so nothing
/// is bundled and the list is always the current one.
///
/// Why only themes and snippets: both are CSS, which can only change how Spotify looks. Extensions and custom apps
/// are JavaScript written against `Spicetify.Platform`, the player and React internals that Spicetify patches into the
/// desktop app; the web player has none of them, so they couldn't run, and Wisp doesn't run strangers' scripts on a
/// page you're signed in to. A theme's own script (`include`, `theme.js`) is skipped for the same reason, and the
/// store says so on themes that have one.
public enum SpicetifyMarketplace {
    public static let snippetsURL = URL(string: "https://raw.githubusercontent.com/spicetify/marketplace/main/resources/snippets.json")!
    public static let blocklistURL = URL(string: "https://raw.githubusercontent.com/spicetify/marketplace/main/resources/blacklist.json")!
    public static let classMapURL = URL(string: "https://raw.githubusercontent.com/spicetify/cli/main/css-map.json")!
    /// The official themes' repo, whose `manifest.json` lists them all.
    public static let officialRepo = SpicetifyRepo(owner: "spicetify", name: "spicetify-themes", branch: "master", stars: 0)
    /// Snippet previews are paths in the Marketplace's repo.
    static let marketplaceFiles = URL(string: "https://raw.githubusercontent.com/spicetify/marketplace/main/")!

    /// The biggest file Wisp downloads from the catalog (a theme's CSS, a list).
    public static let maxDownloadBytes = 2_000_000
    /// A snippet longer than this is skipped: snippets are meant to be a few lines.
    public static let maxSnippetBytes = 50_000
    /// Community repos per page of GitHub search (its most).
    public static let pageSize = 100

    /// A page of community theme repos, most-starred first.
    public static func communitySearchURL(page: Int) -> URL {
        var parts = URLComponents(string: "https://api.github.com/search/repositories")!
        parts.queryItems = [
            .init(name: "q", value: "topic:spicetify-themes"), .init(name: "sort", value: "stars"),
            .init(name: "order", value: "desc"), .init(name: "per_page", value: String(pageSize)),
            .init(name: "page", value: String(max(page, 1))),
        ]
        return parts.url!
    }

    // MARK: Reading

    /// The snippets, without any that are empty, too long or listed twice.
    public static func snippets(from data: Data) -> [SpicetifySnippet] {
        struct Raw: Decodable { let title: String?; let description: String?; let code: String?; let preview: String? }
        guard let raw = try? JSONDecoder().decode([Raw].self, from: data) else { return [] }
        var seen: Set<String> = []
        return raw.compactMap { item in
            guard let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty,
                  let code = item.code?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty,
                  code.utf8.count <= maxSnippetBytes else { return nil }
            let snippet = SpicetifySnippet(title: title, summary: item.description ?? "", code: code,
                                           preview: item.preview.flatMap { resolve($0, base: marketplaceFiles) })
            return seen.insert(snippet.id).inserted ? snippet : nil
        }
    }

    /// The repos on a page of GitHub search results, without archived ones.
    public static func repos(fromSearch data: Data) -> [SpicetifyRepo] {
        struct Page: Decodable { let items: [Item] }
        struct Item: Decodable {
            struct Owner: Decodable { let login: String }
            let name: String; let owner: Owner; let default_branch: String?; let stargazers_count: Int?; let archived: Bool?
        }
        guard let page = try? JSONDecoder().decode(Page.self, from: data) else { return [] }
        return page.items.compactMap { item in
            item.archived == true ? nil : SpicetifyRepo(owner: item.owner.login, name: item.name,
                                                        branch: item.default_branch ?? "main", stars: item.stargazers_count ?? 0)
        }
    }

    /// How many repos the search found in all (to know whether there's another page).
    public static func total(fromSearch data: Data) -> Int {
        struct Page: Decodable { let total_count: Int? }
        return (try? JSONDecoder().decode(Page.self, from: data))?.total_count ?? 0
    }

    /// The repos the Marketplace hides (broken, malicious or asked to be removed), as lowercased "owner/name".
    public static func blocklist(from data: Data) -> Set<String> {
        struct List: Decodable { let repos: [String] }
        guard let list = try? JSONDecoder().decode(List.self, from: data) else { return [] }
        return Set(list.repos.compactMap { entry in
            guard let url = URL(string: entry), url.host?.lowercased() == "github.com" else { return nil }
            let parts = url.path.split(separator: "/")
            return parts.count >= 2 ? "\(parts[0])/\(parts[1])".lowercased() : nil
        })
    }

    /// The themes a repo's `manifest.json` lists (one object or a list). Paths are resolved against the repo (or the
    /// entry's own `branch`); a theme needs CSS or colors to be listed.
    public static func themes(fromManifest data: Data, repo: SpicetifyRepo) -> [SpicetifyCatalogTheme] {
        struct Author: Decodable { let name: String? }
        struct Entry: Decodable {
            let name: String?; let description: String?; let preview: String?; let usercss: String?
            let schemes: String?; let include: [String]?; let branch: String?; let authors: [Author]?; let tags: [String]?
        }
        let entries: [Entry]
        if let list = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = list
        } else if let one = try? JSONDecoder().decode(Entry.self, from: data) {
            entries = [one]
        } else {
            return []
        }
        return entries.compactMap { entry in
            guard let name = entry.name?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            let base = repo.files(branch: entry.branch)
            let css = entry.usercss.flatMap { resolve($0, base: base) }
            let colors = entry.schemes.flatMap { resolve($0, base: base) }
            guard css != nil || colors != nil else { return nil }
            return SpicetifyCatalogTheme(
                name: String(name.prefix(60)), summary: entry.description ?? "",
                authors: (entry.authors ?? []).compactMap(\.name).filter { !$0.isEmpty },
                preview: entry.preview.flatMap { resolve($0, base: base) }, userCSS: css, colorINI: colors,
                hasScript: !(entry.include ?? []).isEmpty, tags: entry.tags ?? [], repo: repo)
        }
    }

    /// A manifest path: an https URL as it is, or a path in the repo. Anything else (http, file, "..") is refused.
    static func resolve(_ path: String, base: URL) -> URL? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() {
            return scheme == "https" && url.host != nil ? url : nil
        }
        let clean = trimmed.hasPrefix("./") ? String(trimmed.dropFirst(2)) : trimmed
        guard !clean.split(separator: "/").contains("..") else { return nil }
        let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? clean
        return URL(string: encoded, relativeTo: base)?.absoluteURL
    }
}

/// A GitHub repo with Spicetify themes in it.
public struct SpicetifyRepo: Codable, Equatable, Hashable, Sendable {
    public let owner: String
    public let name: String
    public let branch: String
    public let stars: Int

    public init(owner: String, name: String, branch: String, stars: Int) {
        self.owner = owner
        self.name = name
        self.branch = branch
        self.stars = stars
    }

    /// "owner/name", lowercased, as the blocklist has it.
    public var key: String { "\(owner)/\(name)".lowercased() }
    public var page: URL { URL(string: "https://github.com/\(owner)/\(name)")! }
    public var manifest: URL { files(branch: nil).appendingPathComponent("manifest.json") }

    /// The base for paths in the repo, on `branch` or the repo's own.
    func files(branch other: String? = nil) -> URL {
        let branch = (other?.isEmpty == false ? other! : branch)
        let parts = [owner, name, branch].map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? $0 }
        return URL(string: "https://raw.githubusercontent.com/\(parts.joined(separator: "/"))/")!
    }
}

/// A theme in the Marketplace: where its colors and CSS are, who made it, and whether it also has a script (which
/// Wisp leaves out, so it may look less finished than its screenshot).
public struct SpicetifyCatalogTheme: Identifiable, Equatable, Sendable {
    public let name: String
    public let summary: String
    public let authors: [String]
    public let preview: URL?
    public let userCSS: URL?
    public let colorINI: URL?
    public let hasScript: Bool
    public let tags: [String]
    public let repo: SpicetifyRepo

    public var id: String { repo.key + "/" + name }

    /// Whether `query` is in its name, summary, authors or tags.
    public func matches(_ query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return true }
        return ([name, summary, repo.name] + authors + tags).contains { $0.localizedCaseInsensitiveContains(q) }
    }
}

/// One of the Marketplace's CSS snippets: a few lines that change one thing (hide a button, round the covers).
/// Installed snippets are kept whole in `ModSettings.spotifySnippets`, so they work without the catalog.
public struct SpicetifySnippet: Codable, Equatable, Identifiable, Sendable {
    public var title: String
    public var summary: String
    /// The snippet as written, with Spicetify's readable class names.
    public var code: String
    public var preview: URL?
    /// `code` with Spicetify's readable class names translated for the web player (`SpicetifyClassMap`), once a map
    /// was at hand.
    public var css: String?

    public init(title: String, summary: String, code: String, preview: URL? = nil, css: String? = nil) {
        self.title = String(title.prefix(80))
        self.summary = String(summary.prefix(400))
        self.code = code
        self.preview = preview
        self.css = css
    }

    /// Stable across catalog updates: made from the title.
    public var id: String { Self.slug(title) }

    /// The mod's id in the store and the Mods menu.
    public var modID: String { ModCatalog.spotifySnippetPrefix + id }

    /// A snippet is a page style for Spotify's web player: several can be on at once.
    public var mod: Mod {
        Mod(id: modID, title: title,
            summary: summary.isEmpty ? "A Spicetify snippet for Spotify's web player." : summary,
            symbol: "curlybraces", effect: .style(sites: [ModCatalog.spotifyWebPlayer], css: css ?? code))
    }

    static func slug(_ title: String) -> String {
        let lowered = title.lowercased().unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "-" }
        return String(lowered).split(separator: "-").joined(separator: "-")
    }
}
