import Foundation

/// How much of each item there is right now: bytes on disk where known, and how many sites, pages or entries.
///
/// Why both: WebKit only reports sizes through a private call (see `WebsiteDataCleaner`), so sizes may be missing
/// and the page falls back to counts. Counts also say more than bytes for cookies ("142 sites") and history.
public struct CleanupEstimate: Equatable, Sendable {
    public struct Amount: Equatable, Sendable {
        /// Bytes on disk, or nil when WebKit won't say.
        public var bytes: Int64?
        /// Sites (cache, cookies, site data), pages (history) or entries (downloads).
        public var count: Int

        public init(bytes: Int64? = nil, count: Int = 0) {
            self.bytes = bytes
            self.count = count
        }

        public var isEmpty: Bool { count == 0 && (bytes ?? 0) == 0 }
    }

    public var amounts: [CleanupItem: Amount]

    public init(amounts: [CleanupItem: Amount] = [:]) {
        self.amounts = amounts
    }

    public subscript(item: CleanupItem) -> Amount? { amounts[item] }

    /// Bytes the chosen items take up, counting only items whose size is known; nil when none is.
    public func bytes(of items: Set<CleanupItem>) -> Int64? {
        let known = items.compactMap { amounts[$0]?.bytes }
        return known.isEmpty ? nil : known.reduce(0, +)
    }

    /// Whether there's anything to clear among the chosen items (unknown items count as something).
    public func hasSomething(in items: Set<CleanupItem>) -> Bool {
        items.contains { amounts[$0].map { !$0.isEmpty } ?? true }
    }

    /// Each sized item's share of `bytes(of:)` over every item, largest first: the page's bar.
    public func shares() -> [(item: CleanupItem, fraction: Double)] {
        let sized = CleanupItem.allCases.compactMap { item in amounts[item]?.bytes.map { (item, $0) } }
            .filter { $0.1 > 0 }
        let total = sized.reduce(Int64(0)) { $0 + $1.1 }
        guard total > 0 else { return [] }
        return sized.sorted { $0.1 > $1.1 }.map { ($0.0, Double($0.1) / Double(total)) }
    }

    // MARK: Words

    /// "210 MB", or "Nothing" for zero (rather than "Zero KB").
    public static func size(_ bytes: Int64) -> String {
        guard bytes > 0 else { return "Nothing" }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    /// The row's measure: its size if known (cache, site data), otherwise how many of it there are.
    public static func detail(for item: CleanupItem, _ amount: Amount) -> String {
        if amount.isEmpty { return "Nothing" }
        switch item {
        case .cache, .siteData:
            if let bytes = amount.bytes { return size(bytes) }
            return sites(amount.count)
        case .cookies: return sites(amount.count)
        case .history: return count(amount.count, "page", "pages")
        case .downloads: return count(amount.count, "file", "files")
        }
    }

    static func sites(_ count: Int) -> String { Self.count(count, "site", "sites") }

    static func count(_ count: Int, _ one: String, _ many: String) -> String {
        let number = count.formatted(.number)
        return count == 1 ? "1 \(one)" : "\(number) \(many)"
    }
}
