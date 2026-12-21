import Foundation

/// A Space's color. The real colors live in DesignSystem (`WispTheme.space(_:)`); this is just the choice.
public enum SpaceColor: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Breeze is Wisp's own black and white.
    /// Sage, a muted grey-green, is Wisp's look and the default for new Spaces (DECISIONS.md "Sage").
    /// Silver is a polished, cool metal: Wisp's black and white with a shine.
    case breeze, sage, silver, lavender, rose, ocean, mint, sunset, sand, forest, graphite

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .breeze: "Black & white"
        case .sage: "Sage"
        case .silver: "Silver"
        case .lavender: "Lavender"
        case .rose: "Rose"
        case .ocean: "Ocean"
        case .mint: "Mint"
        case .sunset: "Sunset"
        case .sand: "Sand"
        case .forest: "Forest"
        case .graphite: "Graphite"
        }
    }
}

#if !STOCK_WISP
/// A named set of tabs ("Work", "Personal") with its own icon and color, like Arc's Spaces.
///
/// Why: people keep unrelated browsing apart without juggling windows. A Space can also keep its own
/// cookies, logins and site data (`isolatesData`), so you can be signed in to two accounts at once.
/// Definitions are app-wide (every window offers the same Spaces); each window keeps its own tabs per Space.
public struct Space: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    /// An SF Symbol name.
    public var icon: String
    public var color: SpaceColor
    /// Uses its own website data store instead of the shared one. Chosen when the Space is created.
    public var isolatesData: Bool
    /// What the Space is for (Study, Dev, Everyday): Wisp's look, start page and suggestions shift with it.
    public var place: SpacePlace
    /// Hidden behind Touch ID (or the Mac's password) until unlocked (`AppLockState`).
    public var isLocked = false
    public var memoryBudget: MemoryBudget = .off
    /// The proxy this Space's pages go through. Only used when it keeps its own cookies (`isolatesData`); the
    /// others share one store, so they share `BrowserSettings.proxy`.
    public var proxy: ProxyServer?

    public init(id: UUID = UUID(), name: String, icon: String = "wisp.spark", color: SpaceColor = .sage,
                isolatesData: Bool = false, place: SpacePlace = .everyday) {
        self.id = id
        self.name = name
        self.icon = icon
        self.color = color
        self.isolatesData = isolatesData
        self.place = place
    }

    private enum CodingKeys: String, CodingKey { case id, name, icon, color, isolatesData, place, isLocked, proxy, memoryBudget }

    /// Spaces saved before places existed get a guess from their name and icon (a "Bio" Space becomes Study).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        icon = try c.decode(String.self, forKey: .icon)
        color = (try? c.decode(SpaceColor.self, forKey: .color)) ?? .breeze
        isolatesData = (try? c.decodeIfPresent(Bool.self, forKey: .isolatesData)) ?? false
        place = (try? c.decodeIfPresent(SpacePlace.self, forKey: .place)) ?? SpacePlace.guess(name: name, icon: icon)
        isLocked = (try? c.decodeIfPresent(Bool.self, forKey: .isLocked)) ?? false
        memoryBudget = (try? c.decode(MemoryBudget.self, forKey: .memoryBudget)) ?? .off
        proxy = try? c.decodeIfPresent(ProxyServer.self, forKey: .proxy)
    }

    /// The Space everyone starts with. Its id is fixed so old sessions (from before Spaces) and every window
    /// agree on it.
    public static let home = Space(id: UUID(uuidString: "5A1E0000-0000-4000-8000-000000000001")!, name: "Home",
                                   icon: "wisp.home", color: .sage)

    /// Icons offered in the Space editor: Wisp's own ("wisp." names, drawn by DesignSystem's `WispIcon`).
    /// Spaces saved with an SF Symbol name (before Wisp had its own icons) keep showing it.
    public static let iconChoices = [
        "wisp.home", "wisp.work", "wisp.study", "wisp.code", "wisp.music", "wisp.compass", "wisp.bag", "wisp.heart",
        "wisp.spark", "wisp.leaf", "wisp.cloud", "wisp.sun", "wisp.moon", "wisp.wave", "wisp.dice", "wisp.coffee",
    ]

    /// A spoken name for an icon ("wisp.compass" → "Compass", "briefcase.fill" → "Briefcase"), for VoiceOver.
    public static func iconName(_ symbol: String) -> String {
        let name = symbol.hasPrefix("wisp.") ? String(symbol.dropFirst(5)) : symbol
        let words = name.replacingOccurrences(of: ".fill", with: "").split(separator: ".").joined(separator: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }

    /// A name for a new Space that isn't taken yet ("Space 2", "Space 3", …).
    public static func suggestedName(existing: [Space]) -> String {
        let names = Set(existing.map { $0.name.lowercased() })
        var number = existing.count + 1
        while names.contains("space \(number)") { number += 1 }
        return "Space \(number)"
    }

    /// A color the existing Spaces don't use yet, so new Spaces look different by default.
    public static func suggestedColor(existing: [Space]) -> SpaceColor {
        let used = Set(existing.map(\.color))
        return SpaceColor.allCases.first { !used.contains($0) } ?? SpaceColor.allCases[existing.count % SpaceColor.allCases.count]
    }
}

/// Operations on the ordered list of Spaces, kept here so they're tested and shared with iOS later.
public enum SpaceList {
    /// Always at least one Space; duplicate ids (a hand-edited file) are dropped.
    public static func normalized(_ spaces: [Space]) -> [Space] {
        var seen = Set<UUID>()
        let unique = spaces.filter { seen.insert($0.id).inserted }
        return unique.isEmpty ? [.home] : unique
    }

    /// The Space `offset` steps from `id`, wrapping around. Unknown ids start from the first Space.
    public static func neighbor(of id: UUID, offset: Int, in spaces: [Space]) -> Space? {
        guard !spaces.isEmpty else { return nil }
        let index = spaces.firstIndex { $0.id == id } ?? 0
        let count = spaces.count
        return spaces[((index + offset) % count + count) % count]
    }

    /// The Space to show after `id` is deleted: the one before it, or else the new first one.
    public static func fallback(afterRemoving id: UUID, from spaces: [Space]) -> Space? {
        guard let index = spaces.firstIndex(where: { $0.id == id }) else { return spaces.first }
        let remaining = spaces.filter { $0.id != id }
        guard !remaining.isEmpty else { return nil }
        return remaining[max(0, index - 1)]
    }

    /// Moves a Space to a new position (for drag-to-reorder).
    public static func moving(_ id: UUID, to destination: Int, in spaces: [Space]) -> [Space] {
        guard let index = spaces.firstIndex(where: { $0.id == id }) else { return spaces }
        var result = spaces
        let space = result.remove(at: index)
        result.insert(space, at: min(max(destination, 0), result.count))
        return result
    }
}
#endif
