import Foundation

/// Setup's "Pick your tools": a few packs of tools and mods for the kinds of people who use Wisp, on top of the
/// everyday tools everyone gets. Picking a pack installs everything in it; unpicking takes out what no other picked
/// pack shares. "Just browsing" is picking none.
///
/// Why packs: a small browser only works if people can make it theirs quickly. One choice in setup ("I'm a student")
/// gives a browser that feels made for them, and the Mods store is there for everything else.
public enum ModPack: String, CaseIterable, Sendable, Identifiable {
    case student, work, play

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .student: "Student"
        case .work: "Work"
        case .play: "Music & games"
        }
    }

    public var detail: String {
        switch self {
        case .student: "Quiz me, Explain simply, lecture notes, study sessions and Focus. Uses Apple's on-device assistant."
        case .work: "Notes, page alerts, sites as apps, a side bar for chat and mail, Focus and the assistant."
        case .play: "Spotify in the sidebar, Boosts for restyling sites, and retro sounds as you browse and type."
        }
    }

    public var systemImage: String {
        switch self {
        case .student: "graduationcap"
        case .work: "briefcase"
        case .play: "gamecontroller"
        }
    }

    /// The tools it switches on (requirements included, so unpicking takes them out too).
    public var tools: [BrowserFeature] {
        switch self {
        case .student: [.quiz, .explainSimply, .lectureMode, .studySessions, .focus, .notes, .assistant]
        case .work: [.notes, .pageWatch, .webApps, .sideApps, .focus, .assistant]
        case .play: [.miniPlayer, .boosts]
        }
    }

    /// Looks and sounds it installs and turns on.
    public var looks: [String] {
        switch self {
        case .student: ["style.highlighter"]
        case .work: []
        case .play: ["sounds.retro", "keys.mechanical"]
        }
    }

    /// Everything in the pack, as store mods.
    public var mods: [Mod] { tools.map(ModCatalog.tool) + looks.compactMap(ModCatalog.look(id:)) }

    /// What everyone starts with, pack or no pack.
    public static let everyday: [BrowserFeature] = ModToolGroup.everyday.features
}

public extension BrowserSettings {
    /// A pack counts as picked while everything in it is installed.
    func isChosen(_ pack: ModPack) -> Bool { pack.mods.allSatisfy(isInstalled) }

    var chosenPacks: [ModPack] { ModPack.allCases.filter(isChosen) }

    /// Picks a pack (installs all of it) or unpicks it (uninstalls what no other picked pack has, never the everyday
    /// tools).
    mutating func choose(_ pack: ModPack, _ on: Bool) {
        if on {
            for mod in pack.mods where !isInstalled(mod) { install(mod) }
            return
        }
        let others = chosenPacks.filter { $0 != pack }
        let kept = Set(others.flatMap(\.mods).map(\.id) + ModPack.everyday.map { ModCatalog.tool($0).id })
        for mod in pack.mods where !kept.contains(mod.id) { uninstall(mod) }
    }

    /// "Just browsing": unpicks every pack.
    mutating func chooseNoPacks() {
        for pack in chosenPacks { choose(pack, false) }
    }

    /// A new person's starting point: the everyday tools on, every other tool off. Core features aren't touched.
    mutating func startWithEverydayTools() {
        for tool in ModCatalog.tools {
            guard let feature = tool.feature else { continue }
            setEnabled(feature, ModPack.everyday.contains(feature))
        }
    }
}
