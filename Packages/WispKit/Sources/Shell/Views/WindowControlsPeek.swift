import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

extension BrowserWindowModel {
    /// The window buttons (close, minimize, zoom) have a place of their own: the top row of a sidebar on the
    /// left, or a tab bar on top. Anywhere else (Focus included) they'd sit over the page, so they stay hidden
    /// until the pointer comes to the top-left corner.
    var windowControlsHaveRoom: Bool {
        if isFocusing || isZen { return false }
        let layout = settings.settings.layout
        // The compact sidebar is too narrow for them: they come back on hovering the corner, as with no sidebar.
        return isSidebarVisible && ((layout == .sidebarLeft && !isSidebarCompact) || layout == .compactTop)
    }

    /// Whether the window buttons show right now (the window controller fades them in and out).
    var windowControlsVisible: Bool {
        // The compact sidebar draws its own in their place.
        if stripDrawsWindowButtons && isSidebarVisible && !isZen { return false }
        return windowControlsHaveRoom || cornerRevealsWindowControls || peekRevealsWindowControls
    }
}

/// With no title bar, the page reaches the window's top edge. The window buttons come back when the pointer
/// reaches the top-left corner, on a small floating pill that also holds the sidebar button and back/forward
/// while the sidebar is hidden.
///
/// Why: the title bar only held the page's title (already in the sidebar) and the window buttons, so it was a
/// strip of the screen spent on nothing. Costs nothing until shown: an invisible tracking rectangle that
/// doesn't catch clicks, so the page under it works as usual.
struct WindowControlsPeek: View {
    let model: BrowserWindowModel
    @State private var hideTask: Task<Void, Never>?
    @Environment(\.wispMotion) private var motion

    /// How long the pointer may be away before the pill goes (forgiving a quick overshoot).
    private static let hideDelay: Duration = .milliseconds(450)
    private static let leading: CGFloat = 4
    private static let top: CGFloat = 2
    private static let height: CGFloat = 32

    var body: some View {
        // Without a sidebar's own controls next to the page, the pill brings the sidebar button and back/forward.
        // Focus keeps the sidebar away, so there it's only the window buttons.
        let bringsNavigation = !model.isFocusing
            && (model.isZen || !model.isSidebarVisible || !model.settings.settings.layout.isSidebar)
        let width = SidebarMetrics.toggleLeading - Self.leading + (bringsNavigation ? 3 * 30 + 6 : 0)
        ZStack(alignment: .topLeading) {
            if model.cornerRevealsWindowControls, !model.peekRevealsWindowControls {
                HStack(spacing: 2) {
                    Spacer().frame(width: SidebarMetrics.toggleLeading - Self.leading)
                    if bringsNavigation {
                        SidebarToggleButton(model: model)
                        IconButton(WispIcon.back, help: model.settings.shortcuts.hint("Back", for: .back),
                                   isEnabled: model.selectedTab?.canGoBack ?? false) { model.goBack() }
                        IconButton(WispIcon.forward, help: model.settings.shortcuts.hint("Forward", for: .forward),
                                   isEnabled: model.selectedTab?.canGoForward ?? false) { model.goForward() }
                    }
                }
                .frame(width: width, height: Self.height, alignment: .leading)
                .wispSurface(cornerRadius: 11)
                .wispShadow(radius: 14, y: 4, opacity: 0.18)
                .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
            }
            HoverZone { inside in inside ? show() : scheduleHide() }
                .frame(width: width, height: Self.height)
                .accessibilityHidden(true)
        }
        .padding(.leading, Self.leading)
        .padding(.top, Self.top)
        .onDisappear {
            hideTask?.cancel()
            model.cornerRevealsWindowControls = false
        }
    }

    private func show() {
        hideTask?.cancel()
        guard !model.cornerRevealsWindowControls else { return }
        withMotion(motion) { model.cornerRevealsWindowControls = true }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: Self.hideDelay)
            guard !Task.isCancelled else { return }
            // Stay while a button's menu or tooltip drag is tracking the pointer.
            if RunLoop.main.currentMode == .eventTracking {
                scheduleHide()
                return
            }
            withMotion(motion) { model.cornerRevealsWindowControls = false }
        }
    }
}

/// An invisible rectangle that reports the pointer coming in and going out, without catching clicks or
/// scrolls (they reach whatever is under it, like the page). A tracking area is used rather than `onHover`,
/// which would need the view to take the clicks too.
struct HoverZone: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> HoverZoneView {
        let view = HoverZoneView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: HoverZoneView, context: Context) {
        view.onChange = onChange
    }
}

final class HoverZoneView: NSView {
    var onChange: (Bool) -> Void = { _ in }

    override init(frame: NSRect) {
        super.init(frame: frame)
        // `.inVisibleRect` keeps the area matched to the view as it moves, resizes or scrolls, so it's added once.
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) { onChange(true) }
    override func mouseExited(with event: NSEvent) { onChange(false) }
}
