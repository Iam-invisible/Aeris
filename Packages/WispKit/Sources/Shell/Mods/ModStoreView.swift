import BrowserCore
import DesignSystem
import SwiftUI

/// Mods ▸ Browse Mods…: Wisp's mod store, laid out like the Mac App Store and shown as a page in the browser window
/// (`AppPage.mods`). A sidebar with search, Discover, Tools (Wisp's own features, by group), Looks & sounds (one entry
/// per kind) and Installed; Discover has a turning spotlight, collections, a soundboard and shelves of picture cards;
/// each mod has its own product page with its picture big, to try out. Get installs a look and turns it on, or
/// switches a tool's feature on; Uninstall takes a look out of the Mods menu, or switches a tool off.
///
/// Why like an app store: it's the layout people already know for "browse, look, get". The look stays Wisp's: ink on
/// paper, with color only inside the mods' pictures (`ModScene`), which show what each one does.
struct ModStoreView: View {
    let settings: SettingsStore
    @State private var section = ModStoreSection.discover
    /// The product page on top of the section, if one is open.
    @State private var product: Mod?
    @State private var query = ""
    /// The page's big moving picture (always at the top) hasn't been scrolled away.
    @State private var stageInView = true
    @State private var installing: Set<String> = []
    @State private var preview = ModPreviewPlayer()
    /// The Spicetify Marketplace, made the first time the Spotify themes page opens and kept while the store is.
    @State private var marketplace: SpicetifyMarketplaceStore?
    /// Opens a Settings pane (a tool's Open button).
    let openSettings: (BrowserFeature) -> Void

    /// `section` and `product` say where the store opens (Discover by default).
    init(settings: SettingsStore, section: ModStoreSection = .discover, product: Mod? = nil,
         openSettings: @escaping (BrowserFeature) -> Void = { _ in }) {
        self.settings = settings
        self.openSettings = openSettings
        _section = State(initialValue: section)
        _product = State(initialValue: product)
    }

    var body: some View {
        HStack(spacing: 0) {
            ModStoreSidebar(section: section, query: $query, installedCount: settings.settings.installedCount,
                            select: select)
                .frame(width: 208)
            WispDivider(.vertical)
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if !settings.settings.isEnabled(.mods) { featureOff.padding(.bottom, 18) }
                        content
                            .id(pageID)
                            // The next page rises into place; the old one just goes, so they never stack up.
                            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 14)), removal: .identity))
                    }
                    .frame(maxWidth: 1040, alignment: .leading)
                    .padding(.horizontal, 28)
                    .padding(.top, 22)
                    .padding(.bottom, 32)
                    .frame(maxWidth: .infinity)
                    .id(Self.top)
                }
                .scrollIndicators(.automatic)
                .environment(\.modStageInView, stageInView)
                // Asked of the scroll view rather than the picture itself: a lazy stack keeps a picture it has scrolled
                // past without telling it, and it would go on moving unseen.
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y < 360 } action: { _, inView in stageInView = inView }
                .onChange(of: section) { scroller.scrollTo(Self.top, anchor: .top) }
                .onChange(of: product) { scroller.scrollTo(Self.top, anchor: .top) }
                .onChange(of: query) { scroller.scrollTo(Self.top, anchor: .top) }
            }
        }
        .onDisappear { preview.stop() }
    }

    private static let top = "top"

    /// Which page is showing, for the transition between them. Typing in search stays on one page.
    private var pageID: String {
        if let product { return product.id }
        return query.trimmingCharacters(in: .whitespaces).isEmpty ? "\(section)" : "search"
    }

    @ViewBuilder
    private var content: some View {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if let product, let product = current(product) {
            ModProductPage(mod: product, actions: actions, installing: installing,
                           backTitle: trimmed.isEmpty ? section.title : "Search") {
                withMotion(settings.settings.motion) { self.product = nil }
            }
        } else if !trimmed.isEmpty {
            ModSearchPage(query: trimmed, actions: actions, installing: installing)
        } else {
            switch section {
            case .discover: ModDiscoverPage(actions: actions, installing: installing, select: select, surprise: surprise)
            case .tools(let group): ModGridPage(title: group.displayName, subtitle: group.blurb,
                                                mods: ModCatalog.tools(in: group), actions: actions, installing: installing)
            case .kind(let kind):
                VStack(alignment: .leading, spacing: 24) {
                    ModGridPage(title: kind.displayName, subtitle: kind.storeBlurb,
                                mods: settings.settings.mods.looks.filter { $0.kind == kind }, actions: actions,
                                installing: installing)
                    if kind == .spotifyTheme {
                        SpicetifyImportCard(imported: settings.settings.mods.importedSpotifyTheme?.name) {
                            SpicetifyImporter.chooseAndImport(into: settings, classMap: marketplace?.classMap)
                        }
                        if let marketplace {
                            SpicetifyMarketplaceSection(settings: settings, store: marketplace)
                                .padding(.top, 8)
                        } else {
                            Color.clear.frame(height: 1).onAppear { marketplace = SpicetifyMarketplaceStore() }
                        }
                    }
                }
            case .collection(let id):
                if let collection = ModCollection.collection(id: id) {
                    ModGridPage(title: collection.title, subtitle: collection.subtitle, mods: collection.mods,
                                actions: actions, installing: installing) { collection.mods.forEach(install) }
                }
            case .installed: ModInstalledPage(actions: actions) { select(.discover) }
            }
        }
    }

    /// The mod as it is now: the imported Spotify theme and Spicetify snippets change (another scheme, another
    /// import, a newer translation) and go away when they're uninstalled, which closes their page.
    private func current(_ mod: Mod) -> Mod? {
        mod.id == ModCatalog.importedSpotifyThemeID || mod.id.hasPrefix(ModCatalog.spotifySnippetPrefix)
            ? settings.settings.mods.look(id: mod.id) : mod
    }

    private var actions: ModStoreActions {
        ModStoreActions(settings: settings, preview: preview, install: install,
                        open: { mod in withMotion(settings.settings.motion) { product = mod } },
                        openSettings: openSettings)
    }

    private func select(_ next: ModStoreSection) {
        withMotion(settings.settings.motion) {
            section = next
            product = nil
            query = ""
        }
    }

    /// Opens a mod you don't have (any mod, once you have them all).
    private func surprise() {
        let new = ModCatalog.all.filter { !settings.settings.isInstalled($0) }
        guard let mod = (new.isEmpty ? ModCatalog.all : new).randomElement() else { return }
        withMotion(settings.settings.motion) { product = mod }
    }

    private var featureOff: some View {
        WispCard(padding: 14) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mods are turned off")
                    Text("Installed mods do nothing until you turn Mods back on.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button("Turn On") { settings.update { $0.setEnabled(.mods, true) } }
            }
        }
    }

    /// A short beat of "installing" so getting a mod feels like getting something, then it's installed and on.
    private func install(_ mod: Mod) {
        guard !installing.contains(mod.id), !settings.settings.isInstalled(mod) else { return }
        withMotion(settings.settings.motion) { _ = installing.insert(mod.id) }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(ModStoreActions.installBeat))
            withMotion(settings.settings.motion) {
                installing.remove(mod.id)
                settings.update { $0.install(mod) }
            }
        }
    }
}

extension EnvironmentValues {
    /// Whether the big picture at the top of the store's page is in view, so it only moves while it can be seen.
    @Entry var modStageInView = true
}

/// Where the store's sidebar is.
enum ModStoreSection: Hashable {
    case discover, tools(ModToolGroup), kind(ModKind), collection(String), installed

    var title: String {
        switch self {
        case .discover: "Discover"
        case .tools(let group): group.displayName
        case .kind(let kind): kind.displayName
        case .collection(let id): ModCollection.collection(id: id)?.title ?? "Discover"
        case .installed: "Installed"
        }
    }
}

/// The store's sidebar: search, Discover, Tools by group, Looks & sounds by kind, and Installed with its count.
struct ModStoreSidebar: View {
    let section: ModStoreSection
    @Binding var query: String
    let installedCount: Int
    let select: (ModStoreSection) -> Void
    @Namespace private var highlight
    @Environment(\.wispMotion) private var motion

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            WispSearchField("Search", text: $query)
                .padding(.bottom, 12)
            row(.discover, "Discover", "star")
            header("Tools")
            ForEach(ModToolGroup.allCases) { group in
                row(.tools(group), group.displayName, group.systemImage)
            }
            header("Looks & sounds")
            ForEach(ModKind.looks) { kind in
                row(.kind(kind), kind.displayName, kind.systemImage)
            }
            Spacer(minLength: 12)
            row(.installed, "Installed", "arrow.down.circle", badge: installedCount)
        }
        .padding(.horizontal, 12)
        .padding(.top, 20)
        .padding(.bottom, 14)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color.primary.opacity(0.025))
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ target: ModStoreSection, _ title: String, _ symbol: String, badge: Int = 0) -> some View {
        let isCurrent = query.isEmpty && (section == target || isCollection(under: target))
        return Button { select(target) } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .frame(width: 18)
                    .foregroundStyle(isCurrent ? WispPalette.ink : .secondary)
                Text(title)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if badge > 0 {
                    Text("\(badge)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText(value: Double(badge)))
                        .animation(motion.animation, value: badge)
                }
            }
            .font(.system(size: 13, weight: isCurrent ? .semibold : .regular))
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                // One highlight that slides to the page you pick.
                if isCurrent {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(0.08))
                        .matchedGeometryEffect(id: "highlight", in: highlight)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    /// A collection page keeps Discover lit, like an app store's editorial pages.
    private func isCollection(under target: ModStoreSection) -> Bool {
        if target == .discover, case .collection = section { return true }
        return false
    }
}

/// What the store's pages and rows can do, handed to each one.
@MainActor
struct ModStoreActions {
    let settings: SettingsStore
    let preview: ModPreviewPlayer
    let install: (Mod) -> Void
    /// Opens a mod's product page.
    let open: (Mod) -> Void
    let openSettings: (BrowserFeature) -> Void

    /// How long Get's ring takes to fill, in seconds.
    static let installBeat = 0.6

    func isInstalled(_ mod: Mod) -> Bool { settings.settings.isInstalled(mod) }
    /// A tool is on when it's installed; a look can be installed and off.
    func isOn(_ mod: Mod) -> Bool { mod.feature == nil ? settings.settings.mods.isOn(mod.id) : isInstalled(mod) }

    func setOn(_ mod: Mod, _ on: Bool) {
        withMotion(settings.settings.motion) {
            settings.update { current in
                if mod.feature != nil {
                    on ? current.install(mod) : current.uninstall(mod)
                } else {
                    current.mods.set(mod.id, on: on)
                }
            }
        }
    }

    func uninstall(_ mod: Mod) {
        if preview.playingID == mod.id { preview.stop() }
        withMotion(settings.settings.motion) { settings.update { $0.uninstall(mod) } }
    }

    /// A tool's Open: the Settings pane with its options.
    func openTool(_ mod: Mod) {
        if let feature = mod.feature { openSettings(feature) }
    }

    func listen(_ mod: Mod) { preview.toggle(mod, settings: settings.settings.mods) }
    func isPlaying(_ mod: Mod) -> Bool { preview.playingID == mod.id }
}
