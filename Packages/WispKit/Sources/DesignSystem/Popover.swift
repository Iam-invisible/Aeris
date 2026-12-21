import AppKit
import SwiftUI

/// Where a Wisp pop-up prefers to open next to its button. It flips to the other side when there's no room.
public enum WispPopoverPlacement: Sendable, Equatable {
    case below, above
    /// With its top-left corner at this point, in the anchor view's coordinates (a right-click menu at the
    /// pointer). It moves left or up when there's no room.
    case at(CGPoint)
}

/// A small pop-up (the Tools menu, downloads, the sound mixer…) drawn as Wisp's own floating card inside the
/// window, instead of a macOS popover.
///
/// Why: `.popover` brings macOS's frame, arrow and gray material, which looked like a different app next to
/// Wisp's glass cards. This card uses the same surface and shadow as the command bar, and the same motion
/// setting. The button marks where it is (`wispPopover`); the window's root draws it (`wispPopoverHost`), so it
/// can float over the sidebar and the page alike. A click outside (which still reaches what was clicked, as with
/// macOS popovers) or Escape closes it.
public extension View {
    func wispPopover<Card: View>(isPresented: Binding<Bool>, placement: WispPopoverPlacement = .below,
                                 @ViewBuilder content: @escaping () -> Card) -> some View {
        modifier(WispPopoverAnchor(isPresented: isPresented, placement: placement, card: content))
    }

    /// Draws the window's open pop-up. Put it once, on the window's root view.
    func wispPopoverHost() -> some View {
        modifier(WispPopoverHost())
    }
}

/// Whether a Wisp pop-up is open. Something that slides away when the pointer leaves it (the sidebar peeking
/// in over the page) stays while a pop-up opened from it is up, since the pointer has to leave it to reach the card.
@MainActor
public enum WispPopoverState {
    /// Open pop-ups across all windows (one at most per window). Observable, so a sheet behind an open card can
    /// leave Escape to the card.
    static var openCount: Int {
        get { counter.count }
        set { counter.count = newValue }
    }
    public static var isOpen: Bool { openCount > 0 }
    private static let counter = OpenCounter()

    @Observable
    final class OpenCounter {
        var count = 0
    }
}

struct WispPopoverItem: Identifiable {
    let id: UUID
    let anchor: Anchor<CGRect>
    let placement: WispPopoverPlacement
    let content: AnyView
    let dismiss: @MainActor () -> Void
}

struct WispPopoverKey: PreferenceKey {
    static var defaultValue: [WispPopoverItem] { [] }

    static func reduce(value: inout [WispPopoverItem], nextValue: () -> [WispPopoverItem]) {
        value += nextValue()
    }
}

struct WispPopoverAnchor<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    let placement: WispPopoverPlacement
    let card: () -> Card
    @State private var id = UUID()

    func body(content: Content) -> some View {
        let binding = $isPresented
        let id = id
        let placement = placement
        let card = card
        return content.anchorPreference(key: WispPopoverKey.self, value: .bounds) { anchor in
            guard binding.wrappedValue else { return [] }
            return [WispPopoverItem(id: id, anchor: anchor, placement: placement, content: AnyView(card()),
                                    dismiss: { binding.wrappedValue = false })]
        }
    }
}

struct WispPopoverHost: ViewModifier {
    @Environment(\.wispMotion) private var motion

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(WispPopoverKey.self) { items in
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    if let item = items.last {
                        WispPopoverCard(item: item, bounds: proxy.size, anchor: proxy[item.anchor])
                            .id(item.id)
                            // A short drift toward the button's side (the card's layer is window-sized, so no scale).
                            .transition(.opacity.combined(with: .offset(y: item.placement == .above ? 4 : -4)))
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .animation(motion.animation, value: items.last?.id)
            }
        }
    }
}

/// The card itself: measured, then placed next to its button and kept inside the window.
///
/// A card can open another from inside it (a picker in the Shields panel). The window's host never hears about that
/// one, since a card is drawn in the host's overlay and preferences from there don't reach it, so each card draws
/// its own nested card, in window coordinates, and leaves clicks on it alone.
struct WispPopoverCard: View {
    let item: WispPopoverItem
    let bounds: CGSize
    let anchor: CGRect
    /// Told where the card is in the window (nil when it closes), so the card it opened from can ignore clicks on it.
    var onPlaced: (CGRect?) -> Void = { _ in }
    @State private var size: CGSize = .zero
    @State private var nestedFrame: CGRect?
    @Environment(\.wispMotion) private var motion

    private static let margin: CGFloat = 8
    private static let gap: CGFloat = 6

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Window-sized and never moved, so its coordinates are the host's: the card and its button are left alone.
            // A right-click menu (`.at`) closes on any click outside it, its own row included.
            OutsideClickMonitor(ignoring: (isAtPoint ? [CGRect(origin: origin, size: size)]
                                                     : [CGRect(origin: origin, size: size), anchor])
                                    + (nestedFrame.map { [$0] } ?? [])) {
                withMotion(motion) { item.dismiss() }
            }
            .frame(width: bounds.width, height: bounds.height)
            // It watches clicks through an event monitor and never takes one itself, so keep this window-sized AppKit
            // view out of SwiftUI's hit-testing, where it would cover the window.
            .allowsHitTesting(false)
            card
        }
    }

    private var card: some View {
        item.content
            .fixedSize(horizontal: true, vertical: false)
            .wispSurface(cornerRadius: 14)
            .wispShadow(radius: 22, y: 8, opacity: 0.22)
            .background {
                Button("Close") { withMotion(motion) { item.dismiss() } }
                    .keyboardShortcut(.cancelAction)
                    .frame(width: 0, height: 0)
                    .opacity(0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            // Inside the card's accessibility group, so a nested card is part of the modal card, not behind it.
            .overlayPreferenceValue(WispPopoverKey.self) { nested in
                GeometryReader { local in
                    if let inner = nested.last {
                        let origin = origin
                        WispPopoverCard(item: inner, bounds: bounds,
                                        anchor: local[inner.anchor].offsetBy(dx: origin.x, dy: origin.y),
                                        onPlaced: { nestedFrame = $0 })
                            .id(inner.id)
                            .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
                            .offset(x: -origin.x, y: -origin.y)
                            .onDisappear { nestedFrame = nil }
                    }
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .offset(x: origin.x, y: origin.y)
            .opacity(size == .zero ? 0 : 1)
            .onChange(of: size == .zero ? nil : CGRect(origin: origin, size: size), initial: true) { _, frame in
                onPlaced(frame)
            }
    }

    private var isAtPoint: Bool {
        if case .at = item.placement { true } else { false }
    }

    private var origin: CGPoint {
        let margin = Self.margin
        if case .at(let point) = item.placement {
            var x = anchor.minX + point.x
            var y = anchor.minY + point.y
            if x + size.width > bounds.width - margin { x = x - size.width }
            if y + size.height > bounds.height - margin { y = bounds.height - margin - size.height }
            return CGPoint(x: min(max(x, margin), max(margin, bounds.width - size.width - margin)), y: max(y, margin))
        }
        let x = min(max(anchor.midX - size.width / 2, margin), max(margin, bounds.width - size.width - margin))
        let below = anchor.maxY + Self.gap
        let above = anchor.minY - Self.gap - size.height
        let fitsBelow = below + size.height <= bounds.height - margin
        let fitsAbove = above >= margin
        var y = switch item.placement {
        case .above: fitsAbove || !fitsBelow ? above : below
        default: fitsBelow || !fitsAbove ? below : above
        }
        y = min(max(y, margin), max(margin, bounds.height - size.height - margin))
        return CGPoint(x: x, y: y)
    }
}

/// Watches the app's mouse clicks while a card is open and reports one outside it (or in another window). The
/// click goes on to whatever was under it. A local event monitor rather than a transparent catcher: the page
/// (a `WKWebView`) and the window's drag areas are AppKit views that SwiftUI gestures over them never see.
struct OutsideClickMonitor: NSViewRepresentable {
    /// Rectangles in this view's coordinates where clicks don't count: the card, and the button that opened it (so
    /// clicking it again toggles the card closed rather than reopening it).
    let ignoring: [CGRect]
    let onOutside: @MainActor () -> Void

    func makeNSView(context: Context) -> OutsideClickView {
        let view = OutsideClickView()
        view.ignoring = ignoring
        view.onOutside = onOutside
        return view
    }

    func updateNSView(_ view: OutsideClickView, context: Context) {
        view.ignoring = ignoring
        view.onOutside = onOutside
    }

    static func dismantleNSView(_ view: OutsideClickView, coordinator: ()) {
        view.stop()
    }
}

final class OutsideClickView: NSView {
    var ignoring: [CGRect] = []
    var onOutside: @MainActor () -> Void = {}
    private var monitor: Any?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() } else { start() }
    }

    private func start() {
        guard monitor == nil else { return }
        WispPopoverState.openCount += 1
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            // Local monitors run on the main thread.
            MainActor.assumeIsolated { self?.check(event) }
            return event
        }
    }

    func stop() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        WispPopoverState.openCount = max(0, WispPopoverState.openCount - 1)
    }

    private func check(_ event: NSEvent) {
        guard let window else { return }
        // Some events (posted ones, like an accessibility tool's) carry no window: their location is then on screen.
        let target = event.window ?? NSApp.window(withWindowNumber: event.windowNumber)
        var inside = false
        if target === window || (target == nil && window.frame.contains(event.locationInWindow)) {
            let inWindow = event.window == nil ? window.convertPoint(fromScreen: event.locationInWindow) : event.locationInWindow
            let point = convert(inWindow, from: nil)
            // A press outside this window's own area isn't a real click on it (some tools post one at -1, -1).
            guard bounds.contains(point) else { return }
            inside = ignoring.contains { $0.contains(point) }
        }
        guard !inside else { return }
        let onOutside = onOutside
        DispatchQueue.main.async { onOutside() }
    }
}
