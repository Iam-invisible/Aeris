import AppKit
import BrowserCore
import DesignSystem
import Extensions
import SwiftUI
import WebKit

/// Pinned extensions' buttons and the extensions menu: in the sidebar's bottom row, or the compact tab bar. Shows
/// nothing until an extension is installed.
///
/// Why not the address pill: with Shields, Reader, Translate and extensions all over its end, the pill got cluttered
/// and the site's name squeezed. The bottom row has room and is where Wisp's other utility buttons are.
struct ExtensionsToolbar: View {
    let model: BrowserWindowModel
    /// At most this many pinned extensions show (the rest are in the menu), so the row never outgrows its place.
    var maxPinned: Int?

    var body: some View {
        if let service = model.extensions, !service.records.isEmpty {
            let pinned = model.pinnedExtensionIDs
            HStack(spacing: 0) {
                ForEach(maxPinned.map { Array(pinned.prefix($0)) } ?? pinned, id: \.self) { id in
                    ExtensionActionButton(model: model, service: service, id: id)
                }
                ExtensionsMenuButton(model: model, service: service, placement: .below)
            }
        }
    }
}

extension BrowserWindowModel {
    /// Extensions shown in the toolbar: pinned, on and loaded.
    var pinnedExtensionIDs: [String] {
        guard let extensions else { return [] }
        return extensions.records.filter { $0.isPinned && $0.isEnabled && extensions.contexts[$0.id] != nil }.map(\.id)
    }

}

/// One extension's toolbar button: its icon for the shown tab, its badge, and a click that runs its action.
struct ExtensionActionButton: View {
    let model: BrowserWindowModel
    let service: ExtensionsService
    let id: String
    @State private var hovering = false

    var body: some View {
        _ = service.actionRevision // redraw when the extension changes its icon or badge
        let bridge = model.extensionBridge
        let action = bridge?.action(of: id, in: model)
        let name = service.registry.record(id)?.name ?? "Extension"
        let label = action?.label.isEmpty == false ? action!.label : name
        return Button { bridge?.performAction(of: id, in: model) } label: {
            ExtensionIcon(image: action?.icon(for: CGSize(width: 16, height: 16))
                            ?? service.contexts[id]?.webExtension.icon(for: CGSize(width: 16, height: 16)),
                          size: 16)
                .opacity(action?.isEnabled == false ? 0.4 : 1)
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.09 : 0)))
                .overlay(alignment: .bottomTrailing) {
                    if let badge = action?.badgeText, !badge.isEmpty { ExtensionBadge(text: badge) }
                }
                .background(ExtensionPopupAnchor(id: id, bridge: bridge))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp(label)
        .accessibilityLabel(label)
        .accessibilityValue(action?.badgeText ?? "")
        .wispContextMenu {
            ExtensionMenuItems(model: model, service: service, id: id)
        }
    }
}

/// The small count or label an extension shows over its icon.
private struct ExtensionBadge: View {
    let text: String

    var body: some View {
        Text(text.prefix(4))
            .font(.system(size: 8, weight: .bold).monospacedDigit())
            .foregroundStyle(.white)
            .padding(.horizontal, 3)
            .frame(minWidth: 12, minHeight: 11)
            .background(Capsule().fill(Color.red))
            .offset(x: 2, y: 1)
            .allowsHitTesting(false)
    }
}

/// Options, pin and manage items, for an extension's button and its row in the menu.
private struct ExtensionMenuItems: View {
    let model: BrowserWindowModel
    let service: ExtensionsService
    let id: String

    var body: some View {
        let pinned = service.registry.record(id)?.isPinned ?? false
        Button(pinned ? "Unpin from toolbar" : "Pin to toolbar") { service.setPinned(id, !pinned) }
        if let url = service.contexts[id]?.optionsPageURL {
            Button("Options") { model.openNewTab(url: url) }
        }
        WispMenuDivider()
        Button("Manage extensions…") { model.showAppPage(.settings, pane: .extensions) }
    }
}

/// The puzzle piece: every extension that's on, with pin buttons, and links to manage or find more.
private struct ExtensionsMenuButton: View {
    let model: BrowserWindowModel
    let service: ExtensionsService
    var placement: WispPopoverPlacement = .below
    @State private var showsMenu = false
    @State private var hovering = false
    /// An extension picked in the menu. Its action runs once the menu has closed: WebKit's popup is a popover
    /// too, and one shown while ours is closing gets closed with it.
    @State private var pendingAction: String?

    var body: some View {
        Button { showsMenu.toggle() } label: {
            Image(systemName: "puzzlepiece.extension")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.primary.opacity(0.7))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering || showsMenu ? 0.09 : 0)))
                .background(ExtensionPopupAnchor(id: "", bridge: model.extensionBridge))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp("Extensions")
        .accessibilityLabel("Extensions")
        .wispPopover(isPresented: $showsMenu, placement: placement) {
            ExtensionsMenu(model: model, service: service, run: { id in
                pendingAction = id
                showsMenu = false
            }, dismiss: { showsMenu = false })
        }
        .onChange(of: showsMenu) { _, shown in
            guard !shown, let id = pendingAction else { return }
            pendingAction = nil
            // Long enough for the menu's close animation to finish before WebKit's popup opens.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                model.extensionBridge?.performAction(of: id, in: model)
            }
        }
    }
}

private struct ExtensionsMenu: View {
    let model: BrowserWindowModel
    let service: ExtensionsService
    /// Closes the menu, then runs the extension's action.
    let run: (String) -> Void
    let dismiss: () -> Void

    var body: some View {
        let loaded = service.records.filter { $0.isEnabled && service.contexts[$0.id] != nil }
        VStack(alignment: .leading, spacing: 4) {
            Text("Extensions")
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.bottom, 2)
            if loaded.isEmpty {
                Text("No extensions are on.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
            }
            ForEach(loaded) { record in
                ExtensionsMenuRow(model: model, service: service, record: record) { run(record.id) }
            }
            WispDivider().padding(.vertical, 4)
            MenuLink(title: "Find extensions", systemImage: "bag") {
                dismiss()
                if let url = URL(string: "https://chromewebstore.google.com/category/extensions") {
                    model.openNewTab(url: url)
                }
            }
            MenuLink(title: "Manage extensions…", systemImage: "gearshape") {
                dismiss()
                model.showAppPage(.settings, pane: .extensions)
            }
        }
        .padding(8)
        .frame(width: 260)
    }
}

private struct ExtensionsMenuRow: View {
    let model: BrowserWindowModel
    let service: ExtensionsService
    let record: ExtensionRecord
    let run: () -> Void
    @State private var hovering = false

    var body: some View {
        _ = service.actionRevision
        let action = model.extensionBridge?.action(of: record.id, in: model)
        return HStack(spacing: 8) {
            Button(action: run) {
                HStack(spacing: 8) {
                    ExtensionIcon(image: action?.icon(for: CGSize(width: 16, height: 16))
                                    ?? service.contexts[record.id]?.webExtension.icon(for: CGSize(width: 16, height: 16)),
                                  size: 16)
                    Text(record.name).font(.system(size: 13)).lineLimit(1)
                    Spacer(minLength: 0)
                    if let badge = action?.badgeText, !badge.isEmpty {
                        Text(badge).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { service.setPinned(record.id, !record.isPinned) } label: {
                Image(systemName: record.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11))
                    .foregroundStyle(record.isPinned ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .wispHelp(record.isPinned ? "Unpin from toolbar" : "Pin to toolbar")
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
            .fill(Color.primary.opacity(hovering ? 0.07 : 0)))
        .onHover { hovering = $0 }
        .wispContextMenu { ExtensionMenuItems(model: model, service: service, id: record.id) }
    }
}

private struct MenuLink: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 13))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.07 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// An invisible view behind a toolbar button that tells the bridge where that extension's popup should point.
private struct ExtensionPopupAnchor: NSViewRepresentable {
    let id: String
    let bridge: ExtensionBridge?

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        bridge?.registerAnchor(view, for: id)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        bridge?.registerAnchor(view, for: id)
    }
}
