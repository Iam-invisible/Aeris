import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers
import WebEngine

/// Arc-style favorites: big site-icon buttons above the tabs. Clicking one jumps to its open tab
/// (or opens it). Drag tiles to reorder; drop a tab or link here to add it.
///
/// Like Arc, the tiles always fill the row: one favorite is one wide button, two split it in half, and so on up to
/// as many as fit the sidebar's width (`perRow`), after which they wrap.
struct FavoritesGrid: View {
    let model: BrowserWindowModel
    @State private var isTargeted = false

    var body: some View {
        let favorites = model.library.favorites
        Group {
            if favorites.isEmpty {
                if model.draggingTabID != nil {
                    emptyDropZone
                }
            } else {
                let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: min(favorites.count, perRow))
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(favorites) { favorite in
                        FavoriteTile(favorite: favorite, model: model, size: .large)
                    }
                }
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(TintShapeStyle.tint.opacity(isTargeted ? 0.6 : 0), lineWidth: 2))
            }
        }
        .onDrop(of: [.url, .plainText], delegate: FavoritesAreaDrop(model: model, isTargeted: $isTargeted))
    }

    /// How many tiles fit side by side: at least 3, and one more for every ~64 pt of sidebar past that.
    private var perRow: Int {
        let usable = model.sidebarWidth - 32
        return min(max(Int((usable + 6) / 64), 3), 6)
    }

    private var emptyDropZone: some View {
        HStack(spacing: 7) {
            Image(systemName: "star")
            Text("Drop here to add a favorite")
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .foregroundStyle(isTargeted ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.secondary.opacity(0.5))))
        .transition(.opacity)
    }
}

/// One favorite. `.large` is the sidebar's big button; `.compact` is the icon-only chip in the top/bottom bar.
struct FavoriteTile: View {
    enum Size { case large, compact }

    let favorite: Bookmark
    let model: BrowserWindowModel
    let size: Size
    @State private var hovering = false
    @State private var favicon: CGImage?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let active = model.isFavoriteActive(favorite)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        label
            .background {
                if active {
                    WispSelectionPill(theme: model.theme, cornerRadius: cornerRadius)
                } else {
                    shape.fill(Color.primary.opacity(hovering ? 0.10 : (size == .large ? 0.06 : 0)))
                }
            }
            .overlay {
                if model.draggingFavoriteID == favorite.id {
                    shape.fill(Color.primary.opacity(0.08))
                }
            }
            .contentShape(shape)
            .onTapGesture { model.openFavorite(favorite) }
            .onHover { hovering = $0 }
            .wispHelp(favorite.displayTitle)
            .wispContextMenu {
                Button("Open in New Tab") { model.open(favorite.url) }
                Button("Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(favorite.url.absoluteString, forType: .string)
                }
                WispMenuDivider()
                Button("Remove from Favorites") {
                    Task { await model.library.removeBookmark(favorite) }
                }
            }
            .onDrag {
                model.beginDrag(favorite: favorite.id)
                return NSItemProvider(object: favorite.url as NSURL)
            }
            .onDrop(of: [.url, .plainText], delegate: FavoriteTileDrop(target: favorite, model: model))
            .accessibilityLabel(favorite.displayTitle)
            .accessibilityAddTraits(active ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.openFavorite(favorite) }
            .task(id: favorite.url.host()) { await loadFavicon() }
    }

    private var cornerRadius: CGFloat { size == .large ? 12 : 9 }

    private var label: some View {
        FaviconView(image: favicon, size: size == .large ? 22 : 15)
            .frame(maxWidth: size == .large ? .infinity : 32)
            .frame(height: size == .large ? 50 : 32)
    }

    private func loadFavicon() async {
        let host = favorite.url.host()
        if let cached = FaviconLoader.shared.cached(host: host) {
            favicon = cached
            return
        }
        guard let host, let scheme = favorite.url.scheme else { return }
        let candidates = ["/favicon.ico", "/apple-touch-icon.png"].compactMap { URL(string: "\(scheme)://\(host)\($0)") }
        favicon = await FaviconLoader.shared.load(candidates: candidates, host: host)
    }
}

/// Hovering a dragged favorite over another reorders live; dropping a tab adds it before this tile.
private struct FavoriteTileDrop: DropDelegate {
    let target: Bookmark
    let model: BrowserWindowModel

    func dropEntered(info: DropInfo) {
        guard let dragged = model.draggingFavoriteID, dragged != target.id else { return }
        withMotion(model.motion) { model.library.moveFavorite(id: dragged, before: target.id) }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: model.draggingFavoriteID != nil ? .move : .copy)
    }

    func performDrop(info: DropInfo) -> Bool {
        defer { model.endDrag() }
        if model.draggingFavoriteID != nil { return true }
        return DroppedURL.load(from: info) { model.addFavorite(url: $0) }
    }
}

/// The grid as a whole: dropping a tab or link anywhere on it adds a favorite.
private struct FavoritesAreaDrop: DropDelegate {
    let model: BrowserWindowModel
    @Binding var isTargeted: Bool

    func validateDrop(info: DropInfo) -> Bool { model.draggingFavoriteID == nil }
    func dropEntered(info: DropInfo) { isTargeted = true }
    func dropExited(info: DropInfo) { isTargeted = false }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .copy) }

    func performDrop(info: DropInfo) -> Bool {
        isTargeted = false
        defer { model.endDrag() }
        return DroppedURL.load(from: info) { model.addFavorite(url: $0) }
    }
}

/// Reads a web URL from a drop (our own tab drags provide one, and so do links from other apps).
@MainActor
enum DroppedURL {
    static func load(from info: DropInfo, _ handler: @escaping @MainActor (URL) -> Void) -> Bool {
        if let provider = info.itemProviders(for: [.url]).first {
            _ = provider.loadObject(ofClass: NSURL.self) { object, _ in
                guard let url = (object as? NSURL) as URL?, isWeb(url) else { return }
                Task { @MainActor in handler(url) }
            }
            return true
        }
        if let provider = info.itemProviders(for: [.plainText]).first {
            _ = provider.loadObject(ofClass: NSString.self) { object, _ in
                guard let text = object as? String, let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
                      isWeb(url) else { return }
                Task { @MainActor in handler(url) }
            }
            return true
        }
        return false
    }

    nonisolated private static func isWeb(_ url: URL) -> Bool {
        let scheme = url.scheme?.lowercased()
        return scheme == "http" || scheme == "https"
    }
}
