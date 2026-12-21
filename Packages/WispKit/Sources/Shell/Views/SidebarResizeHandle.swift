import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// A thin strip along the sidebar's edge that faces the page: drag it to make the sidebar wider or narrower,
/// double-click it to go back to the usual width. The same width is used by the sidebar that slides in when
/// it's hidden (`SidebarPeek`), and that one has the strip too.
///
/// Why: tab titles and the address need different room on different screens. An AppKit view rather than a
/// SwiftUI gesture, because the sidebar's empty space drags the window and only an AppKit view can say
/// "not here" (`mouseDownCanMoveWindow`) and set the resize cursor.
struct SidebarResizeHandle: View {
    let model: BrowserWindowModel
    /// The window side the sidebar is on.
    let sidebarEdge: HorizontalEdge
    /// How far the strip reaches past the sidebar's edge toward the page. The floating sidebar (`SidebarPeek`)
    /// has a gap and a rounded edge, so its strip straddles the edge: grabbing just outside it still resizes
    /// instead of clicking the page underneath.
    var outset: CGFloat = 0
    var stripWidth: CGFloat = Self.width
    @State private var start: Double?
    @Environment(\.wispMotion) private var motion

    static let width: CGFloat = 8

    var body: some View {
        ResizeStrip(
            onBegin: { start = model.sidebarWidth },
            onDrag: { dragged in
                guard let start else { return }
                model.sidebarLiveWidth = BrowserSettings.sidebarWidth(from: start, dragged: dragged,
                                                                      sidebarOnLeft: sidebarEdge == .leading)
            },
            onEnd: {
                start = nil
                commit(model.sidebarWidth)
            },
            onReset: { withMotion(motion) { commit(BrowserSettings.defaultSidebarWidth) } })
        .frame(width: stripWidth)
        .frame(maxHeight: .infinity)
        .offset(x: sidebarEdge == .leading ? outset : -outset)
        .accessibilityElement()
        .accessibilityLabel("Sidebar width")
        .accessibilityValue("\(Int(model.sidebarWidth)) points")
        .accessibilityAdjustableAction { direction in
            commit(model.sidebarWidth + (direction == .increment ? 20 : -20))
        }
    }

    private func commit(_ width: Double) {
        model.settings.update { $0.sidebarWidth = BrowserSettings.clampedSidebarWidth(width) }
        model.sidebarLiveWidth = nil
    }
}

/// The AppKit strip behind `SidebarResizeHandle`: reports how far the pointer has moved since the press,
/// in screen points (so the sidebar growing under it doesn't feed back into the drag).
struct ResizeStrip: NSViewRepresentable {
    let onBegin: () -> Void
    let onDrag: (Double) -> Void
    let onEnd: () -> Void
    let onReset: () -> Void

    func makeNSView(context: Context) -> ResizeStripView {
        let view = ResizeStripView()
        update(view)
        return view
    }

    func updateNSView(_ view: ResizeStripView, context: Context) {
        update(view)
    }

    private func update(_ view: ResizeStripView) {
        view.onBegin = onBegin
        view.onDrag = onDrag
        view.onEnd = onEnd
        view.onReset = onReset
    }
}

final class ResizeStripView: NSView {
    var onBegin: () -> Void = {}
    var onDrag: (Double) -> Void = { _ in }
    var onEnd: () -> Void = {}
    var onReset: () -> Void = {}
    private var startX: CGFloat?

    override init(frame: NSRect) {
        super.init(frame: frame)
        // Entered/moved too, not just cursor updates: over the page (the floating sidebar) the web view also
        // sets the cursor as the pointer moves, so the strip sets it back each time.
        addTrackingArea(NSTrackingArea(rect: .zero,
                                       options: [.cursorUpdate, .mouseEnteredAndExited, .mouseMoved,
                                                 .activeInKeyWindow, .inVisibleRect],
                                       owner: self))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .columnResize)
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.columnResize.set()
    }

    override func mouseEntered(with event: NSEvent) {
        NSCursor.columnResize.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.columnResize.set()
    }

    override func mouseExited(with event: NSEvent) {
        guard startX == nil else { return }
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            startX = nil
            onReset()
            return
        }
        startX = NSEvent.mouseLocation.x
        onBegin()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let startX else { return }
        NSCursor.columnResize.set()
        onDrag(Double(NSEvent.mouseLocation.x - startX))
    }

    override func mouseUp(with event: NSEvent) {
        guard startX != nil else { return }
        startX = nil
        onEnd()
    }
}
