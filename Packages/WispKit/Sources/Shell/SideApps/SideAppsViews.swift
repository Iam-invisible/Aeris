import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers
import WebEngine

/// The slim bar of side apps at the window's edge, opposite the sidebar: one quiet icon per docked site and a
/// "+" to add more. Click an icon to open the app beside the page; click it again to put it away.
///
/// Why this look: Opera's sidebar has a column of colorful app tiles. Wisp keeps chrome ink on neutral, so the
/// site's own favicon is the only color, the open app gets the same pill as a selected tab, and unread counts
/// are small ink badges.
struct SideAppsBar: View {
    let model: BrowserWindowModel
    @State private var showsAdd = false
    @State private var draggingID: UUID?

    static let width: CGFloat = 40

    var body: some View {
        let host = model.sideApps
        // Spotify opened from the mini player shows here too while it's open, so it can be docked or unloaded.
        let apps = model.settings.settings.sideApps.apps + [host?.extraApp].compactMap { $0 }
        VStack(spacing: 6) {
            ForEach(apps) { app in
                SideAppButton(model: model, app: app, host: host, draggingID: $draggingID)
            }
            if !apps.isEmpty {
                Rectangle()
                    .fill(Color.primary.opacity(0.08))
                    .frame(width: 18, height: 1)
                    .padding(.vertical, 2)
            }
            IconButton("plus", help: "Add a side app", size: 30) { showsAdd.toggle() }
                .wispPopover(isPresented: $showsAdd) {
                    AddSideAppCard(model: model) { showsAdd = false }
                }
            Spacer(minLength: 0)
            // Level with the sidebar's bottom row on the other side.
            if model.vpnButtonInSideAppsBar {
                VPNButton(model: model)
                    .padding(.bottom, 2)
            }
        }
        .padding(.top, 14)
        .frame(width: Self.width)
        .frame(maxHeight: .infinity)
        .onDrop(of: [.text], delegate: SideAppDrop(target: nil, model: model, draggingID: $draggingID))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Side apps")
    }
}

/// One app in the bar: its favicon, an unread badge while it's loaded, the selection pill while it's open.
private struct SideAppButton: View {
    let model: BrowserWindowModel
    let app: SideApp
    let host: SideAppsHost?
    @Binding var draggingID: UUID?
    @State private var hovering = false

    var body: some View {
        let isShown = host?.shownID == app.id
        let isLoaded = host?.isLoaded(app.id) ?? false
        let badge = host?.badge(for: app.id)
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        SideAppGlyph(url: app.url, name: app.name, size: 18, live: host?.page(for: app.id)?.favicon)
            .frame(width: 32, height: 32)
            .background {
                if isShown {
                    WispSelectionPill(theme: model.theme, cornerRadius: 9)
                } else {
                    shape.fill(Color.primary.opacity(hovering ? 0.08 : 0))
                }
            }
            .overlay(alignment: .topTrailing) {
                if let badge {
                    Text(badge)
                        .font(.system(size: 9, weight: .bold).monospacedDigit())
                        .foregroundStyle(WispPalette.paper)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 15, minHeight: 15)
                        .background(Capsule().fill(WispPalette.ink))
                        .offset(x: 4, y: -3)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .overlay(alignment: .leading) {
                // A loaded app that's put away keeps a small dot, like a running app in the Dock.
                if isLoaded, !isShown {
                    Circle().fill(Color.primary.opacity(0.35)).frame(width: 3, height: 3).offset(x: -4)
                }
            }
            .opacity(draggingID == app.id ? 0.4 : 1)
            .contentShape(shape)
            .onTapGesture { model.toggleSideApp(app) }
            .onHover { hovering = $0 }
            .wispHelp(app.name)
            .wispContextMenu {
                Button(isShown ? "Close" : "Open") { model.toggleSideApp(app) }
                Button("Open as Tab") { model.sideAppsHost().openAsTab(app.id) }
                if isLoaded {
                    Button("Reload") { host?.reload(app.id) }
                    Button("Unload") { host?.unload(app.id) }
                }
                if host?.extraApp?.id == app.id {
                    WispMenuDivider()
                    Button("Keep in Side Apps") { model.settings.update { SideApps.add(app, to: &$0.sideApps.apps) } }
                } else {
                    Toggle("Use Phone Layout", isOn: Binding(get: { app.usesPhoneLayout },
                                                             set: { model.setSideAppPhoneLayout(app.id, $0) }))
                    WispMenuDivider()
                    Button("Remove from Side Apps") { model.removeSideApp(app.id) }
                }
            }
            .onDrag {
                draggingID = app.id
                return NSItemProvider(object: app.id.uuidString as NSString)
            }
            .onDrop(of: [.text], delegate: SideAppDrop(target: app.id, model: model, draggingID: $draggingID))
            .accessibilityLabel(badge.map { "\(app.name), \($0) unread" } ?? app.name)
            .accessibilityAddTraits(isShown ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { model.toggleSideApp(app) }
    }
}

/// A side app's icon: the page's own favicon while it's loaded, else the site's cached or fetched one, else the
/// name's first letter in Wisp's wide type (some sites, like Discord, serve no icon at the usual address).
struct SideAppGlyph: View {
    let url: URL
    let name: String
    let size: CGFloat
    var live: CGImage? = nil
    @State private var fetched: CGImage?
    @State private var looked = false

    var body: some View {
        Group {
            if let image = live ?? fetched {
                FaviconView(image: image, size: size)
            } else if looked {
                Text(name.prefix(1).uppercased())
                    .wispTitleFont(size * 0.72)
                    .foregroundStyle(.secondary)
                    .frame(width: size, height: size)
                    .background(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                        .fill(Color.primary.opacity(0.08)))
            } else {
                Color.clear.frame(width: size, height: size)
            }
        }
        .task(id: url.host()) { await load() }
    }

    private func load() async {
        let host = url.host()
        if let cached = FaviconLoader.shared.cached(host: host) {
            fetched = cached
            looked = true
            return
        }
        guard let host, let scheme = url.scheme else { looked = true; return }
        let candidates = ["/favicon.ico", "/apple-touch-icon.png"].compactMap { URL(string: "\(scheme)://\(host)\($0)") }
        fetched = await FaviconLoader.shared.load(candidates: candidates, host: host)
        looked = true
    }
}

/// Dragging an app over another moves it there, live.
private struct SideAppDrop: DropDelegate {
    let target: UUID?
    let model: BrowserWindowModel
    @Binding var draggingID: UUID?

    func validateDrop(info: DropInfo) -> Bool { draggingID != nil }

    func dropEntered(info: DropInfo) {
        guard let dragged = draggingID, let target, dragged != target else { return }
        model.moveSideApp(dragged, before: target)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}

/// The "+" card: add the page you're on, or one of the usual chat, mail and music apps.
private struct AddSideAppCard: View {
    let model: BrowserWindowModel
    let done: () -> Void

    var body: some View {
        let suggestions = SideApps.remainingSuggestions(model.settings.settings.sideApps.apps)
        VStack(alignment: .leading, spacing: 10) {
            Text("Side apps").font(.system(size: 13, weight: .semibold))
            Text("Keep a site one click away. It opens beside the page you're on.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if let tab = model.selectedTab, let url = tab.url, url.host() != nil,
               SideApps.app(for: url, in: model.settings.settings.sideApps.apps) == nil {
                Button {
                    model.addSelectedTabToSideApps()
                    done()
                } label: {
                    HStack(spacing: 8) {
                        FaviconView(image: tab.favicon, size: 14)
                        Text("Add \(tab.displayHost ?? tab.displayTitle)").lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.wispText)
            }
            if !suggestions.isEmpty {
                WispDivider()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(suggestions) { suggestion in
                        SuggestionTile(suggestion: suggestion) {
                            model.addSideApp(suggestion.app)
                            done()
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 270)
    }
}

/// A suggested app: its favicon (once Wisp has one) and name, on a quiet tile.
private struct SuggestionTile: View {
    let suggestion: SideAppSuggestion
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                SideAppGlyph(url: suggestion.url, name: suggestion.name, size: 18)
                Text(suggestion.name)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.10 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityLabel("Add \(suggestion.name)")
    }
}

/// The open side app, beside the page: a slim header (back, name, reload, open as tab, close) over the site.
/// Drag its page-side edge to resize it; the width is shared by every app except Spotify, which has its own (wider)
/// one and a page zoomed to fit it.
struct SideAppPanel: View {
    let model: BrowserWindowModel
    let host: SideAppsHost
    let app: SideApp
    /// The window side the panel's edge faces (the page is on that side).
    let pageEdge: HorizontalEdge
    @State private var start: Double?
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let page = host.page(for: app.id)
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                IconButton("chevron.left", help: "Back", size: 24, isEnabled: host.canGoBack(app.id)) {
                    host.goBack(app.id)
                }
                SideAppGlyph(url: app.url, name: app.name, size: 14, live: page?.favicon)
                Text(app.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                if page?.isLoading == true { ProgressView().controlSize(.mini) }
                Spacer(minLength: 4)
                IconButton("arrow.clockwise", help: "Reload", size: 24) { host.reload(app.id) }
                IconButton("arrow.up.left.and.arrow.down.right", help: "Open as tab", size: 24) { host.openAsTab(app.id) }
                IconButton("xmark", help: "Close", size: 24) { host.hide() }
            }
            .padding(.horizontal, 8)
            .frame(height: 36)
            WispDivider()
            WebContainer(resolve: { host.webView(for: app.id) }, takesFocus: false)
                .id(app.id)
                .onChange(of: host.panelWidth, initial: true) { host.fitToPanel(app.id) }
        }
        .frame(maxHeight: .infinity)
        .wispSurface(cornerRadius: 10)
        .overlay(alignment: pageEdge == .leading ? .leading : .trailing) {
            ResizeStrip(
                onBegin: { start = host.panelWidth },
                onDrag: { dragged in
                    guard let start else { return }
                    // The panel grows toward the page.
                    let range = SideApps.widthRange(for: app)
                    let width = start + (pageEdge == .leading ? -dragged : dragged)
                    host.liveWidth = min(max(width, range.lowerBound), range.upperBound)
                },
                onEnd: {
                    start = nil
                    commit(host.panelWidth)
                },
                onReset: { withMotion(motion) { commit(SideApps.defaultWidth(for: app)) } })
            .frame(width: 8)
            .offset(x: pageEdge == .leading ? -6 : 6)
            .accessibilityElement()
            .accessibilityLabel("Side app width")
        }
    }

    private func commit(_ width: Double) {
        model.settings.update { $0.sideApps.setPanelWidth(width, for: app) }
        host.liveWidth = nil
    }
}
