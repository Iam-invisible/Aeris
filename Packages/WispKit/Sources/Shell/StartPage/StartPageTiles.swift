import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// The start page's site tiles: favorites first, then the sites you visit most (none in private windows).
struct StartPageTiles: View {
    let model: BrowserWindowModel
    let width: CGFloat
    @State private var sites: [StartPageSite] = []
    @State private var appeared = false
    @Environment(\.wispMotion) private var motion

    static let tileWidth: CGFloat = 76
    static let spacing: CGFloat = 10
    static let maxTiles = 8

    var body: some View {
        let perRow = max(1, min(Self.maxTiles, Int((width + Self.spacing) / (Self.tileWidth + Self.spacing))))
        let rows = (sites.count + perRow - 1) / perRow
        let columns = (sites.count + rows - 1) / max(1, rows)
        // Keep the stack mounted when empty so the first load always has a task host.
        VStack(spacing: 15) {
            ForEach(0..<rows, id: \.self) { row in
                HStack(spacing: Self.spacing) {
                    let slice = sites.dropFirst(row * columns).prefix(columns)
                    ForEach(slice) { site in
                        StartPageTile(site: site, model: model)
                            .opacity(appeared ? 1 : 0)
                            .offset(y: appeared || !motion.allowsAmbientMotion ? 0 : 8)
                            .animation(motion.animation?.delay(Double(row) * 0.05), value: appeared)
                    }
                }
            }
        }
        .task(id: TileSources(revision: model.library.historyRevision, favorites: model.library.favorites.map(\.id))) {
            await reload()
        }
    }

    private func reload() async {
        let visited = model.isPrivate ? [] : await model.library.topSites(limit: 24)
        let favorites = model.library.favorites.map { (id: $0.id, url: $0.url, title: $0.title) }
        let tiles = StartPageSites.tiles(favorites: favorites, visited: visited, limit: Self.maxTiles)
        if tiles != sites { sites = tiles }
        if !appeared {
            // One frame later, so the tiles rise in rather than appearing in place.
            await Task.yield()
            appeared = true
        }
    }

    private struct TileSources: Equatable {
        let revision: Int
        let favorites: [Int64]
    }
}

/// One site: its icon on a card tinted with the icon's own color, and a short name under it.
private struct StartPageTile: View {
    let site: StartPageSite
    let model: BrowserWindowModel
    @State private var favicon: CGImage?
    @State private var iconTint: Color?
    @State private var hovering = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.wispMotion) private var motion

    var body: some View {
        Button { open(inBackground: NSEvent.modifierFlags.contains(.command)) } label: {
            VStack(spacing: 9) {
                card
                Text(site.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(hovering ? 1 : 0.76))
                    .lineLimit(1)
                    .frame(width: StartPageTiles.tileWidth)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(StartTileButtonStyle())
        .onHover { inside in withMotion(motion) { hovering = inside } }
        .wispHelp(site.url.host() ?? site.name)
        .wispContextMenu {
            Button("Open") { open(inBackground: false) }
            Button("Open in background") { open(inBackground: true) }
            WispMenuDivider()
            Button("Copy link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(site.url.absoluteString, forType: .string)
            }
        }
        .task(id: site.url) { await loadFavicon() }
        .onReceive(NotificationCenter.default.publisher(for: FaviconLoader.didImprove)) { event in
            if let host = event.object as? String, host == site.url.host() {
                display(FaviconLoader.shared.memoryCached(host: host))
            }
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 15, style: .continuous)
        let dark = colorScheme == .dark
        let tint = iconTint ?? model.theme.accent
        let iconColor = NSColor(tint).usingColorSpace(.sRGB)
        let needsContrast = dark && (iconColor?.brightnessComponent ?? 1) < 0.36
        return ZStack {
            shape.fill(Color.white.opacity(dark ? (needsContrast ? 0.68 : 0.15) : 0.8))
            shape.fill(LinearGradient(colors: [tint.opacity(dark ? 0.10 : 0.05), tint.opacity(dark ? 0.06 : 0.03)],
                                      startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(.white.opacity(hovering ? 0.62 : 0.14), lineWidth: 0.7)
            if let favicon {
                FaviconView(image: favicon, size: 26)
                    .wispShadow(radius: 2, y: 1, opacity: 0.12)
            } else {
                Text(site.name.prefix(1).uppercased())
                    .wispTitleFont(24)
                    .foregroundStyle(tint)
            }
        }
        .frame(width: 50, height: 50)
        .wispShadow(radius: hovering ? 12 : 4, y: hovering ? 5 : 1, opacity: hovering ? 0.11 : 0.05)
        .scaleEffect(hovering && motion.allowsAmbientMotion ? 1.055 : 1)
    }

    private func open(inBackground: Bool) {
        if case .favorite(let id) = site.source, !inBackground,
           let bookmark = model.library.favorites.first(where: { $0.id == id }) {
            model.dismissCommandBar()
            model.openFavorite(bookmark)
        } else {
            if inBackground {
                model.dismissCommandBar()
                model.open(site.url, inBackground: true)
            } else {
                model.openStartLink(site.url)
            }
        }
    }

    private func loadFavicon() async {
        let loader = FaviconLoader.shared
        display(loader.cached(host: site.url.host()))
        guard !model.isPrivate, !model.isLockedOut, model.panicCover == nil else { return }
        let upgraded = await loader.shortcut(for: site.url, through: model.profile.proxiedSession)
        if !Task.isCancelled, let upgraded { display(upgraded) }
    }

    private func display(_ image: CGImage?) {
        guard image !== favicon else { return }
        favicon = image
        iconTint = image.flatMap { FaviconTint.color(of: $0) }
    }
}

/// A tile sinks a little while pressed.
private struct StartTileButtonStyle: ButtonStyle {
    @Environment(\.wispMotion) private var motion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(motion.animation, value: configuration.isPressed)
    }
}
