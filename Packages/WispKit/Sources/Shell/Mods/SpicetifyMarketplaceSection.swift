import BrowserCore
import DesignSystem
import SwiftUI

/// The Spicetify Marketplace at the bottom of the Spotify themes page: every theme and snippet the community has
/// published, with screenshots, search and Get. Themes replace the imported theme (one at a time); snippets mix and
/// show up as page styles in the Mods menu.
struct SpicetifyMarketplaceSection: View {
    let settings: SettingsStore
    let store: SpicetifyMarketplaceStore
    @State private var shelf = Shelf.themes
    @State private var query = ""

    enum Shelf: Hashable { case themes, snippets }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Spicetify Marketplace")
                    .font(.system(size: 20, weight: .semibold))
                Text("Every theme and snippet from the Spicetify community, straight from GitHub. \(Brand.name) translates their CSS for Spotify's web player, so most of each look comes through.")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                WispSegmentedPicker(selection: $shelf, options: [.themes, .snippets]) { option in
                    switch option {
                    case .themes: store.themes.isEmpty ? "Themes" : "Themes (\(store.themes.count))"
                    case .snippets: store.snippets.isEmpty ? "Snippets" : "Snippets (\(store.snippets.count))"
                    }
                }
                .frame(maxWidth: 300)
                Spacer(minLength: 8)
                WispSearchField(shelf == .themes ? "Search themes" : "Search snippets", text: $query)
                    .frame(maxWidth: 240)
            }
            content
            extensionsNote
        }
        .task { await store.loadIfNeeded(into: settings) }
    }

    @ViewBuilder
    private var content: some View {
        switch store.phase {
        case .idle, .loading:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Getting the Marketplace…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, minHeight: 120)
        case .failed(let message):
            VStack(spacing: 12) {
                WispEmptyState("Marketplace unavailable", systemImage: "wifi.exclamationmark", message: message)
                Button("Try Again") { Task { await store.loadIfNeeded(into: settings) } }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        case .loaded:
            switch shelf {
            case .themes: themesGrid
            case .snippets: snippetsGrid
            }
        }
    }

    private let columns = [GridItem(.adaptive(minimum: 230), spacing: 16, alignment: .top)]

    @ViewBuilder
    private var themesGrid: some View {
        let themes = store.themes.filter { $0.matches(query) }
        if themes.isEmpty, !store.loadingMore {
            nothingFound
        } else {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(themes) { theme in
                    SpicetifyMarketplaceCard(
                        title: theme.name, byline: byline(theme.authors, repo: theme.repo), summary: theme.summary,
                        preview: theme.preview,
                        note: theme.hasScript ? "Has a script, which \(Brand.name) leaves out" : nil,
                        state: state(of: theme)
                    ) {
                        Task { await store.get(theme, into: settings) }
                    }
                }
            }
        }
        if store.loadingMore {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Getting community themes…").foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        } else if store.hasMoreThemes {
            VStack(spacing: 6) {
                if let problem = store.moreThemesProblem {
                    Text(problem).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Button("Show More Themes") { Task { await store.loadMoreThemes() } }
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var snippetsGrid: some View {
        let snippets = store.snippets.filter {
            query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) || $0.summary.localizedCaseInsensitiveContains(query)
        }
        if snippets.isEmpty {
            nothingFound
        } else {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(snippets) { snippet in
                    let installed = settings.settings.mods.spotifySnippets.contains { $0.id == snippet.id }
                    SpicetifyMarketplaceCard(
                        title: snippet.title, byline: nil, summary: snippet.summary, preview: snippet.preview,
                        note: nil, state: installed ? .remove : .get
                    ) {
                        if installed {
                            withMotion(settings.settings.motion) {
                                settings.update { $0.mods.uninstall(snippet.modID) }
                            }
                        } else {
                            store.get(snippet, into: settings)
                        }
                    }
                }
            }
        }
    }

    private var nothingFound: some View {
        WispEmptyState(query.isEmpty ? "Nothing here yet" : "Nothing matches “\(query)”", systemImage: "magnifyingglass")
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
    }

    private var extensionsNote: some View {
        WispCard(padding: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "puzzlepiece.extension")
                    .font(.system(size: 16))
                    .foregroundStyle(WispPalette.ink)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Extensions and custom apps aren't here")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text("They're scripts that need Spotify's desktop app patched by Spicetify. The web player doesn't have the parts they call, and \(Brand.name) doesn't run downloaded scripts on pages you're signed in to.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: 640, alignment: .leading)
    }

    private func byline(_ authors: [String], repo: SpicetifyRepo) -> String {
        "by " + (authors.isEmpty ? repo.owner : ListFormatter.localizedString(byJoining: Array(authors.prefix(3))))
    }

    private func state(of theme: SpicetifyCatalogTheme) -> SpicetifyMarketplaceCard.State {
        if store.busy.contains(theme.id) { return .working }
        let imported = settings.settings.mods.importedSpotifyTheme
        return imported?.source == theme.repo.page && imported?.name == theme.name ? .installed : .get
    }
}

/// One theme or snippet in the Marketplace: its screenshot, name, maker, a line about it and its button.
struct SpicetifyMarketplaceCard: View {
    enum State { case get, working, installed, remove }

    let title: String
    let byline: String?
    let summary: String
    let preview: URL?
    let note: String?
    let state: State
    let action: () -> Void

    var body: some View {
        WispCard {
            VStack(alignment: .leading, spacing: 0) {
                screenshot
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(title)
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        button
                    }
                    if let byline {
                        Text(byline).font(.system(size: 11.5)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if !summary.isEmpty, summary != title {
                        Text(summary).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                    }
                    if let note {
                        Label(note, systemImage: "info.circle")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }
                .padding(12)
            }
        }
    }

    private var screenshot: some View {
        Color.primary.opacity(0.05)
            .aspectRatio(16 / 10, contentMode: .fit)
            .overlay {
                if let preview {
                    AsyncImage(url: preview, transaction: Transaction(animation: nil)) { phase in
                        if let image = phase.image {
                            image.resizable().scaledToFill()
                        } else if phase.error != nil {
                            Image(systemName: "photo").foregroundStyle(.tertiary)
                        } else {
                            ProgressView().controlSize(.small)
                        }
                    }
                } else {
                    Image(systemName: "curlybraces").font(.system(size: 22)).foregroundStyle(.tertiary)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var button: some View {
        switch state {
        case .working:
            ProgressView().controlSize(.small).frame(width: 62, height: 24)
        case .installed:
            pill("IN USE", filled: true)
                .accessibilityLabel("\(title) is in use")
        case .get, .remove:
            Button(action: action) { pill(state == .get ? "GET" : "REMOVE", filled: false) }
                .buttonStyle(.plain)
                .accessibilityLabel(state == .get ? "Get \(title)" : "Remove \(title)")
        }
    }

    private func pill(_ text: String, filled: Bool) -> some View {
        Text(text)
            .font(.system(size: 11.5, weight: .bold))
            .tracking(0.4)
            .foregroundStyle(filled ? WispPalette.paper : WispPalette.ink)
            .padding(.horizontal, 12)
            .frame(minWidth: 62, minHeight: 24)
            .background(Capsule().fill(filled ? AnyShapeStyle(WispPalette.ink) : AnyShapeStyle(Color.primary.opacity(0.09))))
            .contentShape(Capsule())
    }
}
