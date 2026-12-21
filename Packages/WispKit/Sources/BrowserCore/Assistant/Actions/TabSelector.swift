import Foundation

/// Which tabs a request means, as the model says it: numbers from the tab list, words or a site to match
/// ("youtube", "current", "all"), and how many of the most recent ones. Turned into tab IDs by plain rules
/// so a small model only has to say what the user said, not do the matching itself.
public struct TabSelector: Equatable, Sendable {
    public var numbers: [Int]
    public var matching: String
    /// The most recently used this many; 0 means all that match.
    public var count: Int

    public init(numbers: [Int] = [], matching: String = "", count: Int = 0) {
        self.numbers = numbers
        self.matching = matching
        self.count = count
    }

    static let currentWords: Set<String> = ["current", "this", "this tab", "current tab", "this page", "selected",
                                            "here", "it"]
    /// "these tabs": the tabs picked with ⌘-click, or the current one when none are picked.
    static let pickedWords: Set<String> = ["these", "these tabs", "those", "those tabs", "picked", "picked tabs",
                                           "selected tabs", "them"]
    static let allWords: Set<String> = ["all", "every", "everything", "all tabs", "every tab", "*"]

    /// Other names for a few sites, so "youtube" also finds youtu.be and "twitter" finds x.com.
    static let siteAliases: [String: [String]] = [
        "youtube": ["youtu.be"], "twitter": ["x.com"], "x": ["twitter.com"], "google docs": ["docs.google.com"],
        "gmail": ["mail.google.com"], "reddit": ["redd.it"],
    ]

    /// The tabs it picks, in list order (or most recent first when `count` is set). Numbers that aren't in
    /// the list are ignored; when none are valid the words are used instead.
    public func resolve(in tabs: [ActionContext.Tab]) -> [ActionContext.Tab] {
        var picked: [ActionContext.Tab] = []
        var seen = Set<UUID>()
        for number in numbers where tabs.indices.contains(number - 1) {
            let tab = tabs[number - 1]
            if seen.insert(tab.id).inserted { picked.append(tab) }
        }
        if picked.isEmpty {
            let wanted = PageControlMatcher.normalized(matching)
            if Self.pickedWords.contains(wanted) {
                picked = tabs.filter(\.isPicked)
                if picked.isEmpty { picked = tabs.filter(\.isSelected) }
            } else if Self.currentWords.contains(wanted) {
                picked = tabs.filter(\.isSelected)
            } else if Self.allWords.contains(wanted) {
                picked = tabs
            } else if !wanted.isEmpty {
                picked = tabs.filter { Self.matches($0, matching) }
            }
        }
        guard count > 0, picked.count > count else { return picked }
        return Array(picked.sorted { $0.lastActivated > $1.lastActivated }.prefix(count))
    }

    /// Endings that name no site on their own, so "com" never matches every tab.
    static let commonEndings: Set<String> = ["com", "org", "net", "io", "co", "app", "dev", "edu", "gov", "info", "me",
                                             "uk", "de", "fr", "ai", "us", "ca", "au", "jp", "www"]

    /// A host's own name: "youtube" for about.youtube.com, "bbc" for bbc.co.uk; nil for addresses like 127.0.0.1.
    static func siteName(of host: String) -> String? {
        let labels = host.split(separator: ".").map(String.init)
        guard !labels.contains(where: { $0.allSatisfy(\.isNumber) }) else { return nil }
        return labels.last { !commonEndings.contains($0) }
    }

    /// The site's name or the words appear in the tab's address host or title. A two-part address the model
    /// passes ("youtube.com") also counts as its name ("youtube"), so it finds about.youtube and youtu.be too.
    static func matches(_ tab: ActionContext.Tab, _ raw: String) -> Bool {
        var site = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        var query = PageControlMatcher.normalized(raw)
        for suffix in [" tabs", " tab", " pages", " page"] {
            if query.hasSuffix(suffix) { query.removeLast(suffix.count) }
            if site.hasSuffix(suffix) { site.removeLast(suffix.count) }
        }
        guard !query.isEmpty else { return false }
        if site.hasPrefix("www.") { site.removeFirst(4) }
        let compact = site.replacingOccurrences(of: " ", with: "")
        let siteLabels = compact.split(separator: ".").map(String.init)
        // "youtube.com" → "youtube"; longer addresses ("docs.google.com") stay exact.
        let name = siteLabels.count == 2 && !commonEndings.contains(siteLabels[0]) ? siteLabels[0] : nil
        let host = tab.host
        if !host.isEmpty {
            // "github" matches github.com and gist.github.com; "github.com" matches itself.
            let labels = host.split(separator: ".").map(String.init).filter { !commonEndings.contains($0) }
            if host == compact || (compact.contains(".") && host.hasSuffix("." + compact)) || labels.contains(compact) {
                return true
            }
            if let name, labels.contains(name) { return true }
            for key in [query, name].compactMap({ $0 }) {
                if let aliases = siteAliases[key], aliases.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
                    return true
                }
            }
        }
        let title = " " + PageControlMatcher.normalized(tab.title) + " "
        return title.contains(" \(query) ") || name.map { title.contains(" \($0) ") } == true
    }
}
