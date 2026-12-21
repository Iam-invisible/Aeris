import AppKit
import BrowserCore
import DesignSystem
import Foundation

/// Spicetify's Marketplace, read live from GitHub while the Spotify themes page is open: the snippets, the official
/// and community themes, the blocklist and the class map (`SpicetifyMarketplace` says where each lives). Getting a
/// theme downloads its `color.ini` and `user.css` once; getting a snippet keeps its few lines. Both are translated
/// for the web player with the class map and kept in settings, so they work offline and with Mods' page script.
///
/// Why made on demand: nothing here runs, downloads or stays in memory until someone opens the page. Requests carry
/// no cookies or personal data (an ephemeral session), and only https URLs from manifests are fetched.
@MainActor @Observable
final class SpicetifyMarketplaceStore {
    enum Phase: Equatable { case idle, loading, loaded, failed(String) }

    private(set) var phase = Phase.idle
    private(set) var snippets: [SpicetifySnippet] = []
    /// The official themes first, then the community's, most-starred repo first.
    private(set) var themes: [SpicetifyCatalogTheme] = []
    private(set) var classMap: SpicetifyClassMap?
    /// Whether GitHub has more community repos to page through.
    private(set) var hasMoreThemes = true
    private(set) var loadingMore = false
    /// Why the last page of community themes didn't load (GitHub limits searches to a few a minute).
    private(set) var moreThemesProblem: String?
    /// Theme and snippet ids being downloaded.
    private(set) var busy: Set<String> = []

    private var page = 0
    private var blocked: Set<String> = []
    private var seenRepos: Set<String> = [SpicetifyMarketplace.officialRepo.key]

    @ObservationIgnored private lazy var session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.httpAdditionalHeaders = ["Accept": "application/json, text/plain, */*"]
        return URLSession(configuration: configuration)
    }()

    /// Loads the catalog the first time (and again after a failure), then translates what's installed with the
    /// fresh class map.
    func loadIfNeeded(into settings: SettingsStore) async {
        switch phase {
        case .loading, .loaded: return
        case .idle, .failed: break
        }
        phase = .loading
        let official = SpicetifyMarketplace.officialRepo
        let session = session
        async let snippetData = Self.fetch(SpicetifyMarketplace.snippetsURL, in: session)
        async let manifestData = Self.fetch(official.manifest, in: session)
        async let mapData = Self.fetch(SpicetifyMarketplace.classMapURL, in: session)
        async let blockData = Self.fetch(SpicetifyMarketplace.blocklistURL, in: session)
        let (snippetsRaw, manifest, map, blocklist) = await (snippetData, manifestData, mapData, blockData)

        snippets = snippetsRaw.map(SpicetifyMarketplace.snippets(from:)) ?? []
        themes = manifest.map { SpicetifyMarketplace.themes(fromManifest: $0, repo: official) } ?? []
        blocked = blocklist.map(SpicetifyMarketplace.blocklist(from:)) ?? []
        classMap = map.flatMap(SpicetifyClassMap.init(json:))
        guard !snippets.isEmpty || !themes.isEmpty else {
            phase = .failed("Couldn't reach the Spicetify Marketplace on GitHub. Check your connection and try again.")
            return
        }
        phase = .loaded
        if let classMap, settings.settings.mods.importedSpotifyTheme != nil || !settings.settings.mods.spotifySnippets.isEmpty {
            var mods = settings.settings.mods
            if mods.retranslateSpotifyCSS(with: classMap) { settings.update { $0.mods = mods } }
        }
        await loadMoreThemes()
    }

    /// The next page of community themes: a GitHub search for repos tagged `spicetify-themes`, then each repo's
    /// manifest (a few at a time).
    func loadMoreThemes() async {
        guard hasMoreThemes, !loadingMore else { return }
        loadingMore = true
        moreThemesProblem = nil
        defer { loadingMore = false }
        guard let data = await fetch(SpicetifyMarketplace.communitySearchURL(page: page + 1)) else {
            moreThemesProblem = "GitHub didn't answer. It allows only a few searches a minute, so try again shortly."
            return
        }
        page += 1
        let repos = SpicetifyMarketplace.repos(fromSearch: data)
        if page * SpicetifyMarketplace.pageSize >= SpicetifyMarketplace.total(fromSearch: data) { hasMoreThemes = false }
        let fresh = repos.filter { !blocked.contains($0.key) && seenRepos.insert($0.key).inserted }
        let session = session
        // Eight manifests at a time, kept in the search's order (most stars first).
        let found = await withTaskGroup(of: (Int, [SpicetifyCatalogTheme]).self) { group in
            func add(_ index: Int, to group: inout TaskGroup<(Int, [SpicetifyCatalogTheme])>) {
                let repo = fresh[index]
                group.addTask {
                    guard let data = await Self.fetch(repo.manifest, in: session) else { return (index, []) }
                    return (index, SpicetifyMarketplace.themes(fromManifest: data, repo: repo))
                }
            }
            var next = 0
            while next < min(8, fresh.count) { add(next, to: &group); next += 1 }
            var results: [(Int, [SpicetifyCatalogTheme])] = []
            while let result = await group.next() {
                results.append(result)
                if next < fresh.count { add(next, to: &group); next += 1 }
            }
            return results.sorted { $0.0 < $1.0 }.flatMap(\.1)
        }
        let known = Set(themes.map(\.id))
        themes += found.filter { !known.contains($0.id) }
    }

    // MARK: Getting

    /// Downloads a theme's colors and CSS and makes it the imported Spotify theme (replacing any other), on.
    func get(_ theme: SpicetifyCatalogTheme, into settings: SettingsStore) async {
        guard !busy.contains(theme.id) else { return }
        busy.insert(theme.id)
        defer { busy.remove(theme.id) }
        let session = session
        async let colors = Self.fetch(theme.colorINI, in: session)
        async let css = Self.fetch(theme.userCSS, in: session)
        let (colorData, cssData) = await (colors, css)
        let text = { (data: Data?) -> String? in data.map { String(decoding: $0, as: UTF8.self) } }
        guard var installed = SpicetifyTheme(name: theme.name, colorINI: text(colorData), userCSS: text(cssData)) else {
            _ = await WispAlertCenter.run(
                WispAlert("Couldn't get \(theme.name)",
                          message: "Its colors and CSS didn't download. The theme may have moved; try again later or pick another.",
                          actions: [.init("OK", role: .primary)]),
                in: NSApp.keyWindow)
            return
        }
        installed.source = theme.repo.page
        installed.authors = theme.authors.isEmpty ? [theme.repo.owner] : theme.authors
        installed.translate(with: classMap)
        withMotion(settings.settings.motion) {
            settings.update { $0.mods.importSpotifyTheme(installed) }
        }
    }

    /// Keeps a snippet (translated for the web player), installed and on.
    func get(_ snippet: SpicetifySnippet, into settings: SettingsStore) {
        var snippet = snippet
        if let classMap { snippet.css = classMap.translate(snippet.code) }
        withMotion(settings.settings.motion) {
            settings.update { $0.mods.installSpotifySnippet(snippet) }
        }
    }

    // MARK: Downloads

    private func fetch(_ url: URL) async -> Data? {
        await Self.fetch(url, in: session)
    }

    /// The body of a 200 response, or nil (no URL, an error, another status, or more than the catalog's size cap).
    nonisolated private static func fetch(_ url: URL?, in session: URLSession) async -> Data? {
        guard let url, url.scheme == "https" else { return nil }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200,
              data.count <= SpicetifyMarketplace.maxDownloadBytes else { return nil }
        return data
    }
}
