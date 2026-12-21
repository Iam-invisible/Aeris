import Foundation

/// The store's Tools: Wisp's own features (Reader, Focus, Quiz me…) listed like mods, so the browser can start
/// small and each person gets the tools they want from the Mods store.
///
/// Why features and not new code: every feature is already built in and creates nothing until it's used, so
/// "installing" one is switching it on (`BrowserSettings.setEnabled`) and uninstalling switches it off, keeping
/// whatever the person saved in it. One switch, one truth: the store, Settings ▸ Tools and setup all read the
/// same `isEnabled`. Core features (tabs, Shields, passwords, audio and picture in picture, Mods itself) aren't in the
/// store, because a browser without them isn't one.
public enum ModToolGroup: String, CaseIterable, Sendable, Identifiable {
    case everyday, productivity, study, extras

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .everyday: "Everyday"
        case .productivity: "Productivity"
        case .study: "Study"
        case .extras: "Music & privacy"
        }
    }

    /// One line for a Discover shelf.
    public var tagline: String {
        switch self {
        case .everyday: "Read, translate, capture and search faster"
        case .productivity: "Notes, alerts, apps and an assistant"
        case .study: "For school and learning"
        case .extras: "Spotify and Proton VPN"
        }
    }

    /// A line under the group page's title.
    public var blurb: String {
        switch self {
        case .everyday: "The tools most people reach for: clean reading, dark pages, translation, screenshots and site searches."
        case .productivity: "Get things done in the browser: notes, page alerts, sites as apps, a side bar, restyling and focus."
        case .study: "Turn what you read and watch into cards, plain words, timed notes and study sessions."
        case .extras: "Music and privacy helpers that work with apps you already have."
        }
    }

    public var systemImage: String {
        switch self {
        case .everyday: "sun.max"
        case .productivity: "checklist"
        case .study: "graduationcap"
        case .extras: "headphones"
        }
    }

    /// The features in this group, in store order.
    public var features: [BrowserFeature] {
        switch self {
        case .everyday: [.reader, .darkMode, .translate, .screenshots, .bangs]
        case .productivity: [.assistant, .askBar, .notes, .pageWatch, .webApps, .sideApps, .boosts, .focus]
        case .study: [.quiz, .explainSimply, .lectureMode, .studySessions]
        case .extras: [.miniPlayer, .vpn]
        }
    }
}

public extension BrowserFeature {
    /// Always there, never in the store: what every browser needs, or what keeps people safe.
    var isCore: Bool { self == .media || self == .passwords || self == .mods }

    /// The store group this feature is listed in (nil for core features).
    var toolGroup: ModToolGroup? { ModToolGroup.allCases.first { $0.features.contains(self) } }

    /// Features that have to be on for this one to do anything; getting it gets them too.
    var requirements: [BrowserFeature] { needsAssistant ? [.assistant] : [] }

    /// Where this feature's options are, for the store's Open button and links. The Tools page has every switch, but a few
    /// features have a section to themselves.
    var settingsPane: SettingsPane {
        switch self {
        case .passwords: .passwords
        case .bangs: .search
        case .vpn: .privacy
        default: .tools
        }
    }
}

public extension ModCatalog {
    /// Every feature in the store, as tool mods, group by group.
    static let tools: [Mod] = ModToolGroup.allCases.flatMap(\.features).map(tool)

    /// The store's tool for `feature`.
    static func tool(_ feature: BrowserFeature) -> Mod {
        Mod(id: "tool.\(feature.rawValue)", title: feature.displayName, summary: feature.summary,
            symbol: feature.systemImage, effect: .tool(feature))
    }

    static func tools(in group: ModToolGroup) -> [Mod] { group.features.map(tool) }
}

public extension Mod {
    /// The feature a tool switches on and off.
    var feature: BrowserFeature? {
        if case .tool(let feature) = effect { return feature }
        return nil
    }

    var toolGroup: ModToolGroup? { feature?.toolGroup }
}

public extension BrowserSettings {
    /// Whether a mod is installed: a tool's feature is on, or a look is in the Mods menu.
    func isInstalled(_ mod: Mod) -> Bool {
        if let feature = mod.feature { return isEnabled(feature) }
        return mods.isInstalled(mod.id)
    }

    /// Gets a mod: a tool switches its feature (and what it needs) on; a look is installed and turned on.
    mutating func install(_ mod: Mod) {
        if let feature = mod.feature {
            for needed in feature.requirements { setEnabled(needed, true) }
            setEnabled(feature, true)
        } else {
            mods.install(mod.id)
        }
    }

    /// Uninstalls a mod: a tool's feature goes off (what you saved in it stays); a look leaves the Mods menu.
    mutating func uninstall(_ mod: Mod) {
        if let feature = mod.feature { setEnabled(feature, false) } else { mods.uninstall(mod.id) }
    }

    /// Installed tools, in store order.
    var installedTools: [Mod] { ModCatalog.tools.filter(isInstalled) }

    /// Everything installed from the store: tools and looks.
    var installedCount: Int { installedTools.count + mods.installedMods.count }

    /// Tools a tool needs that aren't on yet (getting it turns them on).
    func missingRequirements(of mod: Mod) -> [BrowserFeature] {
        (mod.feature?.requirements ?? []).filter { !isEnabled($0) }
    }

    /// Installed tools that stop working when `mod` is uninstalled.
    func dependents(of mod: Mod) -> [Mod] {
        guard let feature = mod.feature else { return [] }
        return installedTools.filter { $0.feature?.requirements.contains(feature) == true }
    }
}
