import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// With the sidebar hidden, pushing the pointer to the window's edge slides the sidebar in over the page as a
/// floating card; moving away slides it out again (like Arc). The sidebar button pins it open. It's as wide as
/// the pinned sidebar, and its inner edge can be dragged to change that width too.
///
/// Why: hiding the sidebar gives the page the whole window, but tabs should stay one gesture away.
struct SidebarPeek: View {
    let model: BrowserWindowModel
    let edge: HorizontalEdge
    let width: CGFloat

    var body: some View {
        // The window buttons' corner and the back/forward row stay clear of the strip.
        EdgePeek(model: model, edge: edge == .leading ? .leading : .trailing, depth: width,
                 zoneInsets: EdgeInsets(top: SidebarMetrics.navRowTop + SidebarMetrics.navRowHeight + 4, leading: 0,
                                        bottom: 0, trailing: 0),
                 // A sidebar peeking from the left has room for the window buttons at its top. (The compact strip
                 // draws its own, stacked at its top.)
                 revealsWindowControls: edge == .leading && !model.stripDrawsWindowButtons) {
            Group {
                if model.isSidebarCompact {
                    CompactSidebarView(model: model)
                } else {
                    SidebarView(model: model, reservesTrafficLights: edge == .leading)
                }
            }
            .frame(width: width)
            .padding(.top, 2)
            .wispSurface(cornerRadius: 14)
            .overlay(alignment: edge == .leading ? .trailing : .leading) {
                // Straddles the card's edge, half over the gap, so the visible edge is easy to grab. The compact
                // strip has a fixed width.
                if !model.isSidebarCompact {
                    SidebarResizeHandle(model: model, sidebarEdge: edge, outset: EdgePeek<EmptyView>.margin - 1,
                                        stripWidth: 10)
                }
            }
        }
    }
}

/// With tabs on top or at the bottom and the tab bar hidden, pushing the pointer to that edge of the window slides
/// the tab bar in over the page, the same way the hidden sidebar peeks in.
///
/// Why: hiding the bar (⌘S) gave the page the whole window, but the tabs could then only be reached from the keyboard.
struct CompactBarPeek: View {
    let model: BrowserWindowModel
    let edge: VerticalEdge

    var body: some View {
        // In full screen the window buttons are in the menu bar's strip, so there's no room to leave for them.
        let windowed = !model.isFullScreen
        // Along the top of a window, the window buttons' corner stays with them (`WindowControlsPeek`). The extra
        // depth takes the bar fully out of sight even when it rests below the menu bar.
        EdgePeek(model: model, edge: edge == .top ? .top : .bottom,
                 depth: CompactTabBar.height + (edge == .top ? 40 : 0),
                 zoneInsets: EdgeInsets(top: 0, leading: edge == .top && windowed ? 84 : 0, bottom: 0, trailing: 0),
                 revealsWindowControls: edge == .top && windowed) {
            // Worked out each time the bar comes in (the window may have moved).
            let overlap = edge == .top ? menuBarOverlap : 0
            // Below the menu bar, the window buttons are under it: no room to leave for them.
            CompactTabBar(model: model, reservesTrafficLights: edge == .top && windowed && overlap == 0)
                .frame(maxWidth: .infinity)
                .wispSurface(cornerRadius: 14)
                // Padding, not an offset: the strip under the menu bar still counts as on the card, so moving up to
                // a menu keeps the bar.
                .padding(.top, overlap)
        }
    }

    /// How far macOS's menu bar reaches over the window's top when it drops down: pushing the pointer to the top
    /// brings it down whenever the window's top is at the screen's top (full screen, or the menu bar set to hide
    /// automatically), and the bar would otherwise slide in under it.
    private var menuBarOverlap: CGFloat {
        guard let window = model.hostWindow, let screen = window.screen,
              window.frame.maxY >= screen.frame.maxY - 1 else { return 0 }
        return max(NSApp.mainMenu?.menuBarHeight ?? 24, screen.safeAreaInsets.top)
    }
}

/// A card that slides in over the page from one of the window's edges while the pointer is at that edge, and slides
/// out when it leaves: the hidden sidebar and the hidden tab bar. Costs nothing until it's shown: only a thin
/// invisible strip along the edge is on screen.
///
/// The card only ever slides (no fade, no insert/remove transition): Liquid Glass doesn't fade cleanly and
/// flashed for a frame as it left, and building the whole sidebar on every reveal ate the slide's first frames.
/// So the card is built once, off-screen, before its first slide, stays built while it's used, stops drawing
/// once it's out of sight, and is let go after a while unused so a hidden bar still costs nothing.
struct EdgePeek<Card: View>: View {
    let model: BrowserWindowModel
    let edge: Edge
    /// The card's size across the edge: a sidebar's width, the tab bar's height.
    let depth: CGFloat
    /// Parts of the edge the hover strip leaves alone (measured along it).
    var zoneInsets = EdgeInsets()
    /// Shows the window buttons while the card is out (it leaves room for them).
    var revealsWindowControls = false
    @ViewBuilder let card: () -> Card
    /// Slid in, or sliding in.
    @State private var isShown = false
    /// The card exists (shown, sliding, or parked out of sight for the next reveal).
    @State private var isMounted = false
    /// Fully slid out: drawn at zero opacity so it costs no compositing.
    @State private var isParked = true
    @State private var hideTask: Task<Void, Never>?
    @State private var revealTask: Task<Void, Never>?
    @State private var unmountTask: Task<Void, Never>?
    @Environment(\.wispMotion) private var motion

    /// How deep the invisible strip along the edge is. The window's 8 pt margin, so it never covers the page.
    private static var hotZoneDepth: CGFloat { 8 }
    /// How long the pointer may be away before the card slides out (forgiving a quick overshoot).
    private static var hideDelay: Duration { .milliseconds(200) }
    /// How long a parked card is kept for the next reveal before it's let go.
    private static var keepParked: Duration { .seconds(30) }
    /// The gap between the card and the window's edge.
    static var margin: CGFloat { 6 }
    private static var shadowRadius: CGFloat { 24 }

    private var isVertical: Bool { edge == .top || edge == .bottom }

    var body: some View {
        ZStack(alignment: alignment) {
            HoverZone { inside in if inside { show() } }
                .frame(width: isVertical ? nil : Self.hotZoneDepth, height: isVertical ? Self.hotZoneDepth : nil)
                .padding(zoneInsets)
                .accessibilityHidden(true)
            if isMounted { slidingCard }
        }
        .frame(maxWidth: isVertical ? .infinity : nil, maxHeight: isVertical ? nil : .infinity)
        // Opening the command bar from the card (address, New Tab) takes over: slide away.
        .onChange(of: model.commandBar.isPresented) { _, presented in if presented { hide() } }
        .onDisappear {
            hideTask?.cancel()
            revealTask?.cancel()
            unmountTask?.cancel()
            if revealsWindowControls { model.peekRevealsWindowControls = false }
        }
    }

    private var alignment: Alignment {
        switch edge {
        case .leading: .leading
        case .trailing: .trailing
        case .top: .top
        case .bottom: .bottom
        }
    }

    private var slidingCard: some View {
        card()
            .wispShadow(radius: Self.shadowRadius, y: 8, opacity: 0.22)
            .padding(Self.margin)
            .offset(x: isVertical || isShown ? 0 : hiddenOffset, y: isVertical && !isShown ? hiddenOffset : 0)
            .opacity(isParked ? 0 : 1)
            .allowsHitTesting(isShown)
            .accessibilityHidden(!isShown)
            // Where the card comes to rest, plus the gap around it, so the pointer resting against the window's
            // edge still counts as on it. Added after the offset so it stays put while the card slides: the pointer
            // already at the edge counts as inside from the start.
            .background {
                if isShown { PointerPresence { inside in inside ? hideTask?.cancel() : scheduleHide() } }
            }
            .zIndex(1)
    }

    /// Far enough to take the card, its gap and its shadow fully past the window's edge.
    private var hiddenOffset: CGFloat {
        let distance = depth + 2 * Self.margin + 2 * Self.shadowRadius
        return edge == .leading || edge == .top ? -distance : distance
    }

    private func show() {
        hideTask?.cancel()
        unmountTask?.cancel()
        guard !isShown, revealTask == nil else { return }
        if revealsWindowControls { model.peekRevealsWindowControls = true }
        if isMounted {
            slideIn()
            return
        }
        // Build the card out of sight first and slide it on the next frame, so building it doesn't stutter the slide.
        isMounted = true
        revealTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            revealTask = nil
            guard !Task.isCancelled else { return }
            slideIn()
        }
    }

    private func slideIn() {
        isParked = false
        withMotion(motion) { isShown = true }
    }

    private func scheduleHide() {
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            try? await Task.sleep(for: Self.hideDelay)
            guard !Task.isCancelled else { return }
            if isBusy {
                scheduleHide()
                return
            }
            hide()
        }
    }

    /// Something opened from the card takes the pointer outside it: a menu, a Wisp pop-up (the Tools menu,
    /// downloads…), a password panel, a tab or the sidebar's edge being dragged, or the Space sheet.
    private var isBusy: Bool {
        RunLoop.main.currentMode == .eventTracking
            || WispPopoverState.isOpen
            || model.hostWindow?.childWindows?.contains(where: holdsThePointer) == true
            || model.draggingTabID != nil
            || model.sidebarLiveWidth != nil
            || model.spaceEditor != nil
    }

    /// A child window opened from the card (a password panel, an extension's popup) keeps it in. Not the
    /// one macOS adds in full screen to hold the title bar it slides down with the menu bar: that one is always
    /// there and "visible", and counting it kept the sidebar from ever sliding away in full screen.
    private func holdsThePointer(_ child: NSWindow) -> Bool {
        child.isVisible && !String(describing: type(of: child)).contains("FullScreen")
    }

    private func hide() {
        hideTask?.cancel()
        if let revealTask {
            // Still being built: never slid in, so just park it.
            revealTask.cancel()
            self.revealTask = nil
            if revealsWindowControls { model.peekRevealsWindowControls = false }
            scheduleUnmount()
        }
        guard isShown else { return }
        if revealsWindowControls { model.peekRevealsWindowControls = false }
        withMotion(motion) {
            isShown = false
        } completion: {
            // Shown again while sliding out: keep drawing.
            guard !isShown else { return }
            isParked = true
            scheduleUnmount()
        }
    }

    private func scheduleUnmount() {
        unmountTask?.cancel()
        unmountTask = Task { @MainActor in
            try? await Task.sleep(for: Self.keepParked)
            guard !Task.isCancelled, !isShown, revealTask == nil else { return }
            isMounted = false
        }
    }
}

/// Reports whether the pointer is over this view, and keeps reporting correctly when hover events don't
/// come: when the view slides in under a pointer that isn't moving, when the pointer leaves through the
/// window's edge, or while another app is in front. Clicks go through to what's under it.
///
/// Why: the peeking sidebar used SwiftUI's `onHover`, which missed exactly those cases and left the sidebar
/// stuck open over the page. A tracking area answers quickly; a light check of the pointer's position every
/// 150 ms, only while the view is on screen, catches anything the tracking area misses.
struct PointerPresence: NSViewRepresentable {
    let onChange: (Bool) -> Void

    func makeNSView(context: Context) -> PointerPresenceView {
        let view = PointerPresenceView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ view: PointerPresenceView, context: Context) {
        view.onChange = onChange
    }

    static func dismantleNSView(_ view: PointerPresenceView, coordinator: ()) {
        view.stop()
    }
}

final class PointerPresenceView: NSView {
    var onChange: (Bool) -> Void = { _ in }
    private var inside: Bool?
    private var poll: Task<Void, Never>?

    override init(frame: NSRect) {
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) { check() }
    override func mouseExited(with event: NSEvent) { check() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() } else { start() }
    }

    private func start() {
        guard poll == nil else { return }
        poll = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                // Ends with the view (it's held weakly, so it can go away between checks).
                guard self?.check() != nil else { return }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
    }

    func stop() {
        poll?.cancel()
        poll = nil
    }

    private func check() {
        guard let window else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        let now = window.isVisible && bounds.contains(point)
        guard now != inside else { return }
        inside = now
        onChange(now)
    }
}
