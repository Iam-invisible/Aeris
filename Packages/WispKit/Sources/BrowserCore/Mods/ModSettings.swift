import Foundation

/// Which mods are installed and which of those are on, and how loud their sounds are (`BrowserSettings.mods`).
///
/// Why installed and on are separate: like apps from a store, a mod you've installed stays in your Mods menu to flip
/// on and off; uninstalling takes it out of the menu altogether. Ids, not mods, are stored, because the catalog can
/// change between versions: an id that no longer exists is simply ignored.
public struct ModSettings: Codable, Equatable, Sendable {
    /// Installed mods, in the order they were installed.
    public var installedIDs: [String] = []
    /// The installed mods that are on, in the order they were turned on.
    public var enabledIDs: [String] = []
    /// Browser and keyboard sounds, 0–1.
    public var soundVolume: Double = 0.5
    /// The ambience loop, 0–1.
    public var ambienceVolume: Double = 0.35
    /// The Spicetify theme someone imported or got from the Marketplace, if any (listed as the mod
    /// `ModCatalog.importedSpotifyThemeID`).
    public var importedSpotifyTheme: SpicetifyTheme?
    /// Spicetify snippets got from the Marketplace, kept whole so they work without it (each is a page style for
    /// Spotify's web player, `SpicetifySnippet.mod`).
    public var spotifySnippets: [SpicetifySnippet] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabledIDs = (try? c.decodeIfPresent([String].self, forKey: .enabledIDs)) ?? []
        installedIDs = (try? c.decodeIfPresent([String].self, forKey: .installedIDs)) ?? []
        // Mods turned on before there was a store count as installed.
        for id in enabledIDs where !installedIDs.contains(id) { installedIDs.append(id) }
        soundVolume = Self.clamped((try? c.decodeIfPresent(Double.self, forKey: .soundVolume)) ?? 0.5)
        ambienceVolume = Self.clamped((try? c.decodeIfPresent(Double.self, forKey: .ambienceVolume)) ?? 0.35)
        importedSpotifyTheme = try? c.decodeIfPresent(SpicetifyTheme.self, forKey: .importedSpotifyTheme)
        spotifySnippets = (try? c.decodeIfPresent([SpicetifySnippet].self, forKey: .spotifySnippets)) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case installedIDs, enabledIDs, soundVolume, ambienceVolume, importedSpotifyTheme, spotifySnippets
    }

    private static func clamped(_ value: Double) -> Double { min(max(value, 0), 1) }

    // MARK: Installed

    /// Every look there is: the catalog's, then the imported Spotify theme, then Spicetify snippets.
    public var looks: [Mod] {
        ModCatalog.looks + [importedSpotifyTheme?.mod].compactMap { $0 } + spotifySnippets.map(\.mod)
    }

    /// A look by id, the imported Spotify theme and snippets included.
    public func look(id: String) -> Mod? {
        if id == ModCatalog.importedSpotifyThemeID { return importedSpotifyTheme?.mod }
        if id.hasPrefix(ModCatalog.spotifySnippetPrefix) { return spotifySnippets.first { $0.modID == id }?.mod }
        return ModCatalog.look(id: id)
    }

    /// Installed mods that still exist, in catalog order.
    public var installedMods: [Mod] {
        let ids = Set(installedIDs)
        return looks.filter { ids.contains($0.id) }
    }

    public func isInstalled(_ id: String) -> Bool { installedIDs.contains(id) }

    /// Installs a mod and turns it on (a filter or sound replaces the one of its kind that was on).
    public mutating func install(_ id: String) {
        guard look(id: id) != nil else { return }
        if !installedIDs.contains(id) { installedIDs.append(id) }
        set(id, on: true)
    }

    /// Turns a mod off and takes it out of the Mods menu. Uninstalling the imported Spotify theme forgets it.
    public mutating func uninstall(_ id: String) {
        enabledIDs.removeAll { $0 == id }
        installedIDs.removeAll { $0 == id }
        if id == ModCatalog.importedSpotifyThemeID { importedSpotifyTheme = nil }
        spotifySnippets.removeAll { $0.modID == id }
    }

    // MARK: Imported Spotify theme

    /// Keeps an imported Spicetify theme (replacing any earlier one), installs it and turns it on.
    public mutating func importSpotifyTheme(_ theme: SpicetifyTheme) {
        importedSpotifyTheme = theme
        install(ModCatalog.importedSpotifyThemeID)
    }

    /// Keeps a Spicetify snippet (replacing an older copy of it), installs it and turns it on.
    public mutating func installSpotifySnippet(_ snippet: SpicetifySnippet) {
        if let index = spotifySnippets.firstIndex(where: { $0.id == snippet.id }) {
            spotifySnippets[index] = snippet
        } else {
            spotifySnippets.append(snippet)
        }
        install(snippet.modID)
    }

    /// Translates the imported theme's and the snippets' CSS again with a newer class map, so they follow Spotify's
    /// renames. Returns whether anything changed.
    @discardableResult
    public mutating func retranslateSpotifyCSS(with map: SpicetifyClassMap) -> Bool {
        guard !map.isEmpty else { return false }
        let before = (importedSpotifyTheme, spotifySnippets)
        importedSpotifyTheme?.translate(with: map)
        for index in spotifySnippets.indices {
            spotifySnippets[index].css = map.translate(spotifySnippets[index].code)
        }
        return before.0 != importedSpotifyTheme || before.1 != spotifySnippets
    }

    /// Picks one of the imported theme's color schemes.
    public mutating func pickSpotifyScheme(_ name: String) {
        guard importedSpotifyTheme?.schemes.contains(where: { $0.name == name }) == true else { return }
        importedSpotifyTheme?.schemeName = name
    }

    // MARK: On and off

    /// The mods that are on and still exist, in catalog order.
    public var enabledMods: [Mod] {
        let ids = Set(enabledIDs)
        return looks.filter { ids.contains($0.id) }
    }

    public var hasAnyOn: Bool { !enabledMods.isEmpty }

    public func isOn(_ id: String) -> Bool { enabledIDs.contains(id) }

    /// The mod of a one-at-a-time kind that's on (the last one turned on, if an old file has several).
    public func active(_ kind: ModKind) -> Mod? {
        enabledIDs.reversed().lazy.compactMap(look(id:)).first { $0.kind == kind }
    }

    /// The page styles, filter and Spotify theme that are on, for the page script.
    public var pageMods: [Mod] {
        enabledMods.filter(\.kind.isForPages)
    }

    /// Turns a mod on or off. Turning one on installs it if it wasn't; turning on a filter or a sound turns the
    /// others of its kind off (they stay installed).
    public mutating func set(_ id: String, on: Bool) {
        enabledIDs.removeAll { $0 == id }
        guard on, let mod = look(id: id) else { return }
        if mod.kind.isOneAtATime {
            let others = Set(enabledIDs.filter { look(id: $0)?.kind == mod.kind })
            enabledIDs.removeAll(where: others.contains)
        }
        if !installedIDs.contains(id) { installedIDs.append(id) }
        enabledIDs.append(id)
    }

    public mutating func toggle(_ id: String) { set(id, on: !isOn(id)) }

    /// Turns every mod off; they stay installed, and volumes stay as they are.
    public mutating func turnAllOff() { enabledIDs = [] }
}
