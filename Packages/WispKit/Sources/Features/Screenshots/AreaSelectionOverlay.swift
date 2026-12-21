import AppKit

/// The view `AreaSelection` lays over the target while the user drags. It sits above the target (a
/// sibling when it can be, so a web view's own subviews stay untouched) and takes the mouse and keyboard
/// until it's done.
@MainActor
final class AreaSelectionOverlay: NSView {
    private weak var target: NSView?
    private var completion: (@MainActor (CGRect?) -> Void)?
    private weak var previousResponder: NSResponder?
    private var resignObserver: NSObjectProtocol?
    private var start: CGPoint?
    private var current: CGPoint?

    /// Drags shorter than this count as a click (which cancels).
    private let minimumSize: CGFloat = 3

    init(target: NSView, completion: @escaping @MainActor (CGRect?) -> Void) {
        self.target = target
        self.completion = completion
        super.init(frame: target.bounds)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Select an area to capture")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Lifecycle

    func install() {
        guard let target else { return finish(nil) }
        if let host = target.superview {
            translatesAutoresizingMaskIntoConstraints = false
            host.addSubview(self, positioned: .above, relativeTo: target)
            NSLayoutConstraint.activate([
                leadingAnchor.constraint(equalTo: target.leadingAnchor),
                trailingAnchor.constraint(equalTo: target.trailingAnchor),
                topAnchor.constraint(equalTo: target.topAnchor),
                bottomAnchor.constraint(equalTo: target.bottomAnchor),
            ])
        } else {
            frame = target.bounds
            autoresizingMask = [.width, .height]
            target.addSubview(self)
        }
        guard let window else { return finish(nil) }
        previousResponder = window.firstResponder
        window.makeFirstResponder(self)
        NSCursor.crosshair.set()
        // Switching away (another window, another app) cancels, so the overlay never lingers.
        resignObserver = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification,
                                                                object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.cancel() }
        }
    }

    func cancel() {
        finish(nil)
    }

    private func finish(_ rect: CGRect?) {
        guard let completion else { return }
        self.completion = nil
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
        resignObserver = nil
        let window = window
        let result = rect.flatMap(convertToTarget)
        removeFromSuperview()
        if let window {
            if let previous = previousResponder as? NSView, previous.window === window {
                window.makeFirstResponder(previous)
            }
            window.invalidateCursorRects(for: window.contentView ?? self)
        }
        NSCursor.arrow.set()
        completion(result)
    }

    /// The selection in the target's coordinates, top-left origin.
    private func convertToTarget(_ rect: CGRect) -> CGRect? {
        guard let target else { return nil }
        var converted = convert(rect, to: target)
        if !target.isFlipped {
            converted.origin.y = target.bounds.minY + (target.bounds.maxY - converted.maxY)
        }
        return converted
    }

    // MARK: - Cursor

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.cursorUpdate, .mouseMoved, .activeAlways, .inVisibleRect],
                                       owner: self))
    }

    override func cursorUpdate(with event: NSEvent) { NSCursor.crosshair.set() }
    override func mouseMoved(with event: NSEvent) { NSCursor.crosshair.set() }

    // MARK: - Input

    override func mouseDown(with event: NSEvent) {
        let point = clamped(convert(event.locationInWindow, from: nil))
        start = point
        current = point
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard start != nil else { return }
        current = clamped(convert(event.locationInWindow, from: nil))
        NSCursor.crosshair.set()
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard start != nil else { return }
        current = clamped(convert(event.locationInWindow, from: nil))
        if let selection, selection.width >= minimumSize, selection.height >= minimumSize {
            finish(selection)
        } else {
            finish(nil)
        }
    }

    override func rightMouseDown(with event: NSEvent) { cancel() }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { cancel() } else { super.keyDown(with: event) }
    }

    override func cancelOperation(_ sender: Any?) { cancel() }

    private var selection: CGRect? {
        guard let start, let current else { return nil }
        return CGRect(x: min(start.x, current.x), y: min(start.y, current.y),
                      width: abs(current.x - start.x), height: abs(current.y - start.y)).integral
    }

    private func clamped(_ point: CGPoint) -> CGPoint {
        CGPoint(x: min(max(point.x, bounds.minX), bounds.maxX), y: min(max(point.y, bounds.minY), bounds.maxY))
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.setFillColor(NSColor.black.withAlphaComponent(0.4).cgColor)
        context.fill(bounds)
        guard let selection, selection.width > 0, selection.height > 0 else {
            drawPill("Drag to capture an area. Press Esc to cancel.", centeredAt: CGPoint(x: bounds.midX, y: bounds.midY))
            return
        }
        context.clear(selection)
        context.setStrokeColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        context.setLineWidth(1)
        context.stroke(selection.insetBy(dx: 0.5, dy: 0.5))

        let label = "\(Int(selection.width)) × \(Int(selection.height))"
        let below = CGPoint(x: selection.midX, y: selection.maxY + 18)
        let inside = CGPoint(x: selection.midX, y: selection.maxY - 18)
        drawPill(label, centeredAt: below.y + 14 < bounds.maxY ? below : inside)
    }

    private func drawPill(_ text: String, centeredAt center: CGPoint) {
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: NSColor.white,
        ]
        let string = NSAttributedString(string: text, attributes: attributes)
        let size = string.size()
        var pill = CGRect(x: center.x - size.width / 2 - 8, y: center.y - size.height / 2 - 4,
                          width: size.width + 16, height: size.height + 8)
        pill.origin.x = min(max(pill.minX, bounds.minX + 4), bounds.maxX - pill.width - 4)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        string.draw(at: CGPoint(x: pill.minX + 8, y: pill.minY + 4))
    }
}
