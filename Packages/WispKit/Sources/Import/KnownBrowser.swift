import Foundation

/// A browser Wisp knows how to import from: where its data lives and which reader applies.
/// The list order is the order the import screen shows them in (most popular first).
struct KnownBrowser: Sendable, Equatable {
    var id: String
    var name: String
    var bundleIdentifier: String
    var family: BrowserFamily
    /// The data folder, relative to the home folder.
    var dataPath: String

    func dataFolder(home: URL) -> URL {
        home.appendingPathComponent(dataPath, isDirectory: true)
    }

    var kinds: [ImportKind] {
        switch family {
        case .chromium, .arc: [.bookmarks, .history, .tabs, .extensions]
        case .firefox, .safari, .orion: [.bookmarks, .history]
        }
    }

    private static let support = "Library/Application Support/"

    static let all: [KnownBrowser] = [
        KnownBrowser(id: "chrome", name: "Google Chrome", bundleIdentifier: "com.google.Chrome",
                     family: .chromium, dataPath: support + "Google/Chrome"),
        KnownBrowser(id: "arc", name: "Arc", bundleIdentifier: "company.thebrowser.Browser",
                     family: .arc, dataPath: support + "Arc/User Data"),
        KnownBrowser(id: "safari", name: "Safari", bundleIdentifier: "com.apple.Safari",
                     family: .safari, dataPath: "Library/Safari"),
        KnownBrowser(id: "brave", name: "Brave", bundleIdentifier: "com.brave.Browser",
                     family: .chromium, dataPath: support + "BraveSoftware/Brave-Browser"),
        KnownBrowser(id: "edge", name: "Microsoft Edge", bundleIdentifier: "com.microsoft.edgemac",
                     family: .chromium, dataPath: support + "Microsoft Edge"),
        KnownBrowser(id: "firefox", name: "Firefox", bundleIdentifier: "org.mozilla.firefox",
                     family: .firefox, dataPath: support + "Firefox"),
        KnownBrowser(id: "zen", name: "Zen", bundleIdentifier: "app.zen-browser.zen",
                     family: .firefox, dataPath: support + "zen"),
        KnownBrowser(id: "dia", name: "Dia", bundleIdentifier: "company.thebrowser.dia",
                     family: .chromium, dataPath: support + "Dia/User Data"),
        KnownBrowser(id: "comet", name: "Comet", bundleIdentifier: "ai.perplexity.comet",
                     family: .chromium, dataPath: support + "Comet"),
        KnownBrowser(id: "vivaldi", name: "Vivaldi", bundleIdentifier: "com.vivaldi.Vivaldi",
                     family: .chromium, dataPath: support + "Vivaldi"),
        KnownBrowser(id: "opera", name: "Opera", bundleIdentifier: "com.operasoftware.Opera",
                     family: .chromium, dataPath: support + "com.operasoftware.Opera"),
        KnownBrowser(id: "opera-gx", name: "Opera GX", bundleIdentifier: "com.operasoftware.OperaGX",
                     family: .chromium, dataPath: support + "com.operasoftware.OperaGX"),
        KnownBrowser(id: "orion", name: "Orion", bundleIdentifier: "com.kagi.kagimacOS",
                     family: .orion, dataPath: support + "Orion"),
        KnownBrowser(id: "chromium", name: "Chromium", bundleIdentifier: "org.chromium.Chromium",
                     family: .chromium, dataPath: support + "Chromium"),
    ]
}
