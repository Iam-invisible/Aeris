import Foundation

/// How eagerly Wisp gets pages ready before you open them.
public enum PrefetchLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Nothing happens before you click.
    case off
    /// Hovering a link opens a connection to its site (DNS + TCP + TLS), so the click skips that wait. So do the
    /// command bar's top result while you type and a sleeping tab you point at.
    case standard
    /// Also loads the command bar's top result in a hidden tab while you type, so Return shows it instantly.
    /// Costs a web process (~50–150 MB) while the command bar is open, so it's opt-in.
    case fast

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .standard: "Connect early"
        case .fast: "Connect early and preload pages"
        }
    }
}

/// What the Mac is doing right now, as far as prefetching cares.
public struct SystemConditions: Sendable, Equatable {
    public var lowPowerMode = false
    public var conservingPower = false
    /// Cellular, a personal hotspot, or anything else macOS marks as expensive.
    public var expensiveNetwork = false
    /// Low Data Mode.
    public var constrainedNetwork = false
    public var memoryPressure: MemoryPressure = .normal
    /// The Mac is running on its battery (not plugged in). Battery saver reads it.
    public var onBattery = false

    public init(lowPowerMode: Bool = false, expensiveNetwork: Bool = false, constrainedNetwork: Bool = false,
                memoryPressure: MemoryPressure = .normal, onBattery: Bool = false) {
        self.lowPowerMode = lowPowerMode
        self.expensiveNetwork = expensiveNetwork
        self.constrainedNetwork = constrainedNetwork
        self.memoryPressure = memoryPressure
        self.onBattery = onBattery
    }
}

/// When prefetching is allowed, and which command-bar result is worth pre-rendering. Pure and unit-tested.
public enum PrefetchPolicy {
    /// Preconnecting is cheap (a socket, no page), so only Low Power Mode, Low Data Mode and critical memory stop it.
    public static func allowsPreconnect(_ level: PrefetchLevel, _ conditions: SystemConditions) -> Bool {
        level != .off && !conditions.lowPowerMode && !conditions.conservingPower && !conditions.constrainedNetwork
            && conditions.memoryPressure != .critical
    }

    /// Pre-rendering loads a whole page, so it needs ideal conditions.
    public static func allowsPrerender(_ level: PrefetchLevel, _ conditions: SystemConditions) -> Bool {
        level == .fast && !conditions.lowPowerMode && !conditions.conservingPower && !conditions.expensiveNetwork
            && !conditions.constrainedNetwork && conditions.memoryPressure == .normal
    }

    #if !STOCK_WISP
    /// The server to open a connection to while you type, so Return skips DNS, TCP and TLS (often 100–300 ms).
    ///
    /// Only the server is contacted (no page, no path, no query), and only for rows you're likely to open: a page
    /// from your history or bookmarks, or your search engine when the top row is a search. A web address typed
    /// out by hand that you've never been to isn't contacted half-typed ("exam" → "exam.com"); its connection
    /// starts when you press Return, as before.
    public static func preconnectTarget(top: CommandSuggestion?, typedText: String,
                                        history: [HistoryEntry], bookmarks: [Bookmark]) -> URL? {
        guard !typedText.trimmingCharacters(in: .whitespaces).isEmpty, let top else { return nil }
        let url: URL
        switch top {
        case .page(let target, _, _):
            url = target
        case .open(let target):
            let key = URLInputResolver.normalizedKey(target)
            let known = bookmarks.contains { URLInputResolver.normalizedKey($0.url) == key }
                || history.contains { URLInputResolver.normalizedKey($0.url) == key }
            guard known else { return nil }
            url = target
        case .search(_, let engine), .searchSuggestion(_, let engine):
            url = engine.searchURL(for: "")
        case .switchToTab, .bang, .clipboard, .ask, .tool, .answer, .readPage:
            return nil
        }
        return origin(of: url)
    }

    #endif
    /// `https://example.com/` for any address on that server; nil for anything that isn't a web page.
    public static func origin(of url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = scheme
        parts.host = host
        parts.port = url.port
        parts.path = "/"
        return parts.url
    }

    #if !STOCK_WISP
    /// The page to pre-render for the command bar's top row, or nil when we aren't confident it will be opened.
    /// Confident means: a web address you've typed before or visit often, or a bookmark. Searches are never
    /// pre-rendered (that would send every half-typed query to the engine).
    public static func prerenderCandidate(top: CommandSuggestion?, typedText: String,
                                          history: [HistoryEntry], bookmarks: [Bookmark]) -> URL? {
        guard typedText.trimmingCharacters(in: .whitespaces).count >= 2, let top else { return nil }
        let url: URL
        switch top {
        case .open(let target): url = target
        case .page(let target, _, _): url = target
        case .search, .searchSuggestion, .switchToTab, .bang, .clipboard, .ask, .tool, .answer, .readPage: return nil
        }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
        let key = URLInputResolver.normalizedKey(url)
        if bookmarks.contains(where: { URLInputResolver.normalizedKey($0.url) == key }) { return url }
        let known = history.first { URLInputResolver.normalizedKey($0.url) == key }
        guard let known, known.typedCount >= 1 || known.visitCount >= 3 else { return nil }
        return url
    }
    #endif
}
