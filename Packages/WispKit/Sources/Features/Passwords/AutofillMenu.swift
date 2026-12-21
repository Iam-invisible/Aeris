import AppKit
import DesignSystem
import SwiftUI
import WebKit

/// One row of the autofill menu.
struct AutofillChoice: Identifiable, Equatable {
    enum Action: Equatable {
        case login(UUID)
        case strongPassword(String)
        case code(UUID)
        case openPasswords
    }

    let id = UUID()
    let title: String
    var subtitle: String?
    let systemImage: String
    let action: Action
}

/// The suggestions under a focused sign-in field: saved usernames, a strong password for sign-up forms, a
/// verification code. It's a panel that never becomes key, so the page's field keeps focus and typing still
/// goes to the page; the page script forwards arrow keys, Return and Escape while it's open.
@MainActor
final class AutofillMenu {
    private var panel: NSPanel?
    private weak var webView: WKWebView?
    private let model = AutofillMenuModel()

    var isShowing: Bool { panel?.isVisible == true }

    /// Hides the menu if it's for `webView`'s field (the page stopped taking typing).
    func hide(for webView: WKWebView) {
        if webView === self.webView { hide() }
    }

    /// Hides the menu if it floats over `window`.
    func hide(in window: NSWindow) {
        if panel?.parent === window || webView?.window === window { hide() }
    }

    /// Shows `choices` under `fieldRect` (the page's viewport coordinates, in CSS pixels).
    func show(_ choices: [AutofillChoice], under fieldRect: CGRect, in webView: WKWebView,
              pick: @escaping (AutofillChoice) -> Void) {
        guard let window = webView.window, !choices.isEmpty else { hide(); return }
        model.choices = choices
        model.selection = nil
        model.pick = { [weak self] choice in
            self?.hide()
            pick(choice)
        }
        let panel = self.panel ?? makePanel()
        self.panel = panel
        self.webView = webView
        let scale = webView.pageZoom * webView.magnification
        // The field's bottom-left corner in the web view (flipped or not), then on screen.
        let fieldBottom = fieldRect.maxY * scale
        let x = fieldRect.minX * scale
        let pointInView = NSPoint(x: x, y: webView.isFlipped ? fieldBottom : webView.bounds.height - fieldBottom)
        let onScreen = window.convertPoint(toScreen: webView.convert(pointInView, to: nil))
        let width = max(260, min(380, fieldRect.width * scale))
        let size = NSSize(width: width, height: CGFloat(choices.count) * 44 + 12)
        var origin = NSPoint(x: onScreen.x, y: onScreen.y - size.height - 4)
        if let screen = window.screen, origin.y < screen.visibleFrame.minY {
            // No room below: open above the field.
            origin.y = onScreen.y + fieldRect.height * scale + 4
        }
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        if panel.parent == nil { window.addChildWindow(panel, ordered: .above) }
        panel.orderFront(nil)
    }

    func hide() {
        guard let panel, panel.isVisible else { return }
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        if let webView { PasswordAutofillScript.menuClosed(in: webView) }
    }

    /// Arrow keys and Return forwarded from the page while the menu is open.
    func handle(_ key: AutofillEvent.Key) {
        guard isShowing else { return }
        let count = model.choices.count
        switch key {
        case .down: model.selection = ((model.selection ?? -1) + 1) % count
        case .up: model.selection = ((model.selection ?? count) - 1 + count) % count
        case .enter:
            if let index = model.selection, model.choices.indices.contains(index) { model.pick?(model.choices[index]) } else { hide() }
        case .escape: hide()
        }
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentView = NSHostingView(rootView: AutofillMenuView(model: model))
        return panel
    }
}

@MainActor
@Observable
final class AutofillMenuModel {
    var choices: [AutofillChoice] = []
    var selection: Int?
    @ObservationIgnored var pick: ((AutofillChoice) -> Void)?
}

private struct AutofillMenuView: View {
    let model: AutofillMenuModel
    @State private var hovered: Int?

    var body: some View {
        VStack(spacing: 2) {
            ForEach(Array(model.choices.enumerated()), id: \.element.id) { index, choice in
                Button { model.pick?(choice) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: choice.systemImage)
                            .font(.system(size: 14))
                            .foregroundStyle(.tint)
                            .frame(width: 22)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(choice.title)
                                .font(.system(size: 13, weight: .medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if let subtitle = choice.subtitle {
                                Text(subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 42)
                    .contentShape(Rectangle())
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(TintShapeStyle.tint.opacity(index == (model.selection ?? hovered) ? 0.16 : 0)))
                }
                .buttonStyle(.plain)
                .onHover { hovered = $0 ? index : (hovered == index ? nil : hovered) }
                .accessibilityLabel(choice.subtitle.map { "\(choice.title), \($0)" } ?? choice.title)
            }
        }
        .padding(6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .wispSurface(cornerRadius: 12)
        // Its own panel, outside the browser window: Wisp's accent rather than the system's blue.
        .tint(WispPalette.accent)
    }
}
