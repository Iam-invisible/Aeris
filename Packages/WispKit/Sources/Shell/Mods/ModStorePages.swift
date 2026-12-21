import BrowserCore
import DesignSystem
import SwiftUI

/// The store's front page: the spotlight, picks that go with what you have, collections, then a shelf of picture
/// cards per kind and tool group, with the soundboard in between. Mixed on purpose, so scrolling keeps turning up
/// something different. Lazy: a shelf is only made when it's about to scroll into view.
struct ModDiscoverPage: View {
    let actions: ModStoreActions
    let installing: Set<String>
    let select: (ModStoreSection) -> Void
    let surprise: () -> Void
    /// Worked out when the page opens and kept, so getting a mod doesn't pull its card from under the pointer.
    @State private var picks: ModSuggestions?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 38) {
            HStack(alignment: .center) {
                ModPageTitle("Discover", trailing: 0)
                Spacer(minLength: 8)
                Button(action: surprise) { Label("Surprise Me", systemImage: "shuffle") }
                    .buttonStyle(.wispPill)
                    .wispHelp("Open a mod you don't have yet")
                    .padding(.trailing, 40) // the page's close button
            }
            .padding(.bottom, -20)
            ModSpotlight(mods: ModCatalog.spotlight(), actions: actions, installing: installing)
            if let picks, picks.mods.count > 2 {
                shelf("Picked for you", "Goes with \(picks.because.map(\.title).formatted(.list(type: .and)))", picks.mods)
            }
            ModShelf(title: "Collections", subtitle: "A few mods that belong together", items: ModCollection.all, cardWidth: 320) { collection in
                ModCollectionCard(collection: collection) { select(.collection(collection.id)) }
            }
            kind(.ambience, "Put on some weather while you work")
            tools(.everyday)
            kind(.filter, "Every page through a different lens")
            ModSoundboard(actions: actions) { select(.kind($0)) }
            kind(.spotifyTheme, "New colors for Spotify's web player")
            tools(.productivity)
            kind(.pageStyle, "Small fixes for the sites you use. Mix as many as you like")
            tools(.study)
            tools(.extras)
        }
        .onAppear { picks = actions.settings.settings.suggestedMods() }
    }

    private func kind(_ kind: ModKind, _ subtitle: String) -> some View {
        shelf(kind.displayName, subtitle, ModCatalog.mods(of: kind)) { select(.kind(kind)) }
    }

    private func tools(_ group: ModToolGroup) -> some View {
        shelf("\(group.displayName) tools", group.tagline, ModCatalog.tools(in: group)) { select(.tools(group)) }
    }

    private func shelf(_ title: String, _ subtitle: String, _ mods: [Mod], seeAll: (() -> Void)? = nil) -> some View {
        ModShelf(title: title, subtitle: subtitle, items: mods, cardWidth: 248, seeAll: seeAll) {
            ModCard(mod: $0, actions: actions, isInstalling: installing.contains($0.id))
        }
    }
}

/// A kind's or a collection's page: its title, a line about it, and every mod as a picture card.
struct ModGridPage: View {
    let title: String
    let subtitle: String
    let mods: [Mod]
    let actions: ModStoreActions
    let installing: Set<String>
    /// Collections: gets everything in it that isn't installed yet.
    var getAll: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack(alignment: .bottom) {
                ModPageTitle(title, subtitle: subtitle, trailing: 0)
                Spacer(minLength: 12)
                if let getAll, !mods.allSatisfy(actions.isInstalled) {
                    Button(action: getAll) { Label("Get All", systemImage: "square.stack") }
                        .buttonStyle(.wispPill)
                        .wispHelp("Get every mod in this collection")
                }
            }
            .padding(.trailing, 40) // the page's close button
            ModCardGrid(mods: mods, actions: actions, installing: installing)
        }
    }
}

/// Search results as cards, or a note when nothing matches.
struct ModSearchPage: View {
    let query: String
    let actions: ModStoreActions
    let installing: Set<String>

    var body: some View {
        let results = ModCatalog.search(query)
        VStack(alignment: .leading, spacing: 24) {
            ModPageTitle("Results for “\(query)”", subtitle: results.isEmpty ? nil : results.count == 1 ? "1 mod" : "\(results.count) mods")
            if results.isEmpty {
                WispEmptyState("No mods match", systemImage: "magnifyingglass",
                               message: "Try a kind, like “sounds” or “filter”, or a site, like “youtube”.")
                    .frame(maxWidth: .infinity)
                    .padding(.top, 30)
            } else {
                ModCardGrid(mods: results, actions: actions, installing: installing)
            }
        }
    }
}

/// Installed: your tools, then your looks and sounds by kind with their switches and Uninstall, then the volumes.
struct ModInstalledPage: View {
    let actions: ModStoreActions
    let discover: () -> Void

    var body: some View {
        let mods = actions.settings.settings.mods
        let tools = actions.settings.settings.installedTools
        let list = mods.installedMods
        VStack(alignment: .leading, spacing: 20) {
            ModPageTitle("Installed", subtitle: list.isEmpty && tools.isEmpty ? nil
                         : "Open a tool's settings, or turn looks and sounds on and off here or in the Mods menu.")
            if !tools.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Tools")
                        .font(.system(size: 19, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    ModRowGrid(mods: tools, actions: actions, installing: [], showsUninstall: true)
                }
            }
            if list.isEmpty && tools.isEmpty {
                VStack(spacing: 14) {
                    WispEmptyState("Nothing installed yet", systemImage: "paintpalette",
                                   message: "Get a tool, a page style, a filter or a sound from Discover. It shows up here.")
                    Button("Discover Mods", action: discover)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
            } else {
                ForEach(ModKind.looks) { kind in
                    let ofKind = list.filter { $0.kind == kind }
                    if !ofKind.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(kind.displayName)
                                .font(.system(size: 19, weight: .bold))
                                .accessibilityAddTraits(.isHeader)
                            ModRowGrid(mods: ofKind, actions: actions, installing: [], showsUninstall: true)
                        }
                    }
                }
                volumes(mods)
                if mods.hasAnyOn {
                    Button("Turn off all mods") { actions.settings.update { $0.mods.turnAllOff() } }
                        .buttonStyle(.wispLink)
                        .padding(.horizontal, 14)
                }
            }
        }
    }

    @ViewBuilder
    private func volumes(_ mods: ModSettings) -> some View {
        let sounds = mods.active(.browserSounds) != nil || mods.active(.keyboardSounds) != nil
        let ambience = mods.active(.ambience) != nil
        if sounds || ambience {
            VStack(alignment: .leading, spacing: 7) {
                WispSectionHeader("Volume").padding(.horizontal, 14)
                WispCard(padding: 14) {
                    VStack(spacing: 10) {
                        if sounds { volumeRow("Sounds", \.mods.soundVolume) }
                        if ambience { volumeRow("Ambience", \.mods.ambienceVolume) }
                    }
                }
            }
            .frame(maxWidth: 540, alignment: .leading)
        }
    }

    private func volumeRow(_ title: String, _ keyPath: WritableKeyPath<BrowserSettings, Double>) -> some View {
        HStack(spacing: 12) {
            Text(title).frame(width: 80, alignment: .leading)
            WispSlider("\(title) volume", value: actions.settings.binding(keyPath))
        }
    }
}

// MARK: Pieces

/// A page's big title (App Store style), with an optional line under it.
struct ModPageTitle: View {
    let title: String
    let subtitle: String?

    /// Room on the right for the page's close button.
    let trailing: CGFloat

    init(_ title: String, subtitle: String? = nil, trailing: CGFloat = 36) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .wispDisplayFont(30)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.trailing, trailing)
    }
}

/// Installed's grid of rows, like the App Store's app rows: three columns (fewer when narrow), a hairline above each row.
struct ModRowGrid: View {
    let mods: [Mod]
    let actions: ModStoreActions
    let installing: Set<String>
    /// Installed page: an Uninstall link under each row's subtitle.
    var showsUninstall = false

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 26, alignment: .top)], alignment: .leading,
                  spacing: 0) {
            ForEach(mods) { mod in
                ModRow(mod: mod, actions: actions, isInstalling: installing.contains(mod.id), showsUninstall: showsUninstall)
            }
        }
    }
}
