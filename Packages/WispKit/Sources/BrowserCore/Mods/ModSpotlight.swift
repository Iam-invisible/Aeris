import Foundation

/// What the Mods store puts in front of you: the day's spotlight line-up and the picks that go with what you have.
///
/// Why computed and not ranked: Wisp doesn't count installs or collect ratings, so the store can't honestly say
/// "popular" or "top". A line-up that changes daily and picks that share a theme with your own mods keep the front
/// page fresh without pretending to know more.
public extension ModCatalog {
    /// The mods the spotlight turns through: today's mod first, then one each of other kinds, so the line-up mixes
    /// looks, sounds and tools. A different set each day, the same all day.
    static func spotlight(on date: Date = .now, count: Int = 5, calendar: Calendar = .current) -> [Mod] {
        let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
        let first = featured(on: date, calendar: calendar)
        let kinds = ModKind.allCases.filter { $0 != first.kind }
        let others = kinds.indices.compactMap { offset -> Mod? in
            let mods = mods(of: kinds[(day + offset) % kinds.count])
            return mods.isEmpty ? nil : mods[day % mods.count]
        }
        return Array(([first] + others).prefix(max(count, 1)))
    }
}

/// Mods that go with ones someone already has, and which of theirs led there ("Goes with Rain and Soft keys").
public struct ModSuggestions: Equatable, Sendable {
    public let mods: [Mod]
    public let because: [Mod]
}

public extension BrowserSettings {
    /// Mods not installed yet that share a collection or a setup pack with installed ones, the closest first. The
    /// everyday tools everyone starts with say nothing about taste, so they don't count. Nil when there's nothing to
    /// go on yet.
    func suggestedMods(limit: Int = 8) -> ModSuggestions? {
        let groups = ModCollection.all.map(\.mods) + ModPack.allCases.map(\.mods)
        let everyday = Set(ModPack.everyday.map { ModCatalog.tool($0).id })
        var scores: [String: Int] = [:]
        var because: [String: Int] = [:]
        for group in groups {
            let have = group.filter { isInstalled($0) && !everyday.contains($0.id) }
            let missing = group.filter { !isInstalled($0) }
            guard !have.isEmpty, !missing.isEmpty else { continue }
            for mod in missing { scores[mod.id, default: 0] += have.count }
            for mod in have { because[mod.id, default: 0] += missing.count }
        }
        guard !scores.isEmpty else { return nil }
        func ranked(_ scores: [String: Int], _ limit: Int) -> [Mod] {
            // Catalog order breaks ties, so the shelf doesn't reshuffle by itself.
            let found = ModCatalog.all.enumerated().compactMap { index, mod in scores[mod.id].map { (mod, $0, index) } }
            return found.sorted { ($1.1, $0.2) < ($0.1, $1.2) }.prefix(limit).map(\.0)
        }
        return ModSuggestions(mods: ranked(scores, limit), because: ranked(because, 2))
    }
}
