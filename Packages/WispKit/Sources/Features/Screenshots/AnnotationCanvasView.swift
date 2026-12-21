import AppKit
import BrowserCore
import DesignSystem

/// The drawing surface of the annotation editor: the capture fitted into the view, the marks on top, and
/// the mouse handling for each tool. Marks are converted to image pixels as they're drawn.
@MainActor
final class AnnotationCanvasView: NSView, NSTextFieldDelegate, NSMenuItemValidation {
    private let document: AnnotationDocument
    private let motion: MotionPreset
    private let imageView = PassThroughView()
    private let inkView = InkView()
    private var draft: Annotation?
    private var dragStart: CGPoint?
    private var textField: NSTextField?
    private var textOrigin: CGPoint = .zero
    private var textSize: CGFloat = 0
    private var lastImageRect: CGRect = .zero
    /// The click that ended text editing (the window hands it to us afterwards); it shouldn't also draw.
    private var finishingClick: Int?

    var onCopy: () -> Void = {}
    var onSave: () -> Void = {}

    /// On-screen sizes in points; marks store them in pixels so they look the same on screen at any zoom.
    private enum OnScreen {
        static let pen: CGFloat = 3
        static let highlighter: CGFloat = 18
        static let arrow: CGFloat = 4
        static let rectangle: CGFloat = 3
        static let text: CGFloat = 20
    }

    init(document: AnnotationDocument, motion: MotionPreset) {
        self.document = document
        self.motion = motion
        super.init(frame: .zero)
        wantsLayer = true
        imageView.wantsLayer = true
        imageView.layer?.contents = document.image
        imageView.layer?.contentsGravity = .resize
        imageView.layer?.minificationFilter = .trilinear
        imageView.layer?.magnificationFilter = .linear
        imageView.layer?.shadowOpacity = 0.35
        imageView.layer?.shadowRadius = 12
        imageView.layer?.shadowOffset = CGSize(width: 0, height: -2)
        inkView.draw = { [weak self] context in self?.drawInk(in: context) }
        addSubview(imageView)
        addSubview(inkView)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Screenshot. Drag to draw on it.")
        document.onChange = { [weak self] in self?.refresh() }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Geometry

    /// Where the image is drawn: fitted into the view, never bigger than its natural (point) size.
    private var imageRect: CGRect {
        let pixels = CGSize(width: document.image.width, height: document.image.height)
        guard pixels.width > 0, pixels.height > 0, bounds.width > 0, bounds.height > 0 else { return .zero }
        let natural = 1 / (window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2)
        let scale = min(natural, bounds.width / pixels.width, bounds.height / pixels.height)
        let size = CGSize(width: pixels.width * scale, height: pixels.height * scale)
        return CGRect(x: ((bounds.width - size.width) / 2).rounded(), y: ((bounds.height - size.height) / 2).rounded(),
                      width: size.width, height: size.height)
    }

    /// View points per image pixel.
    private var displayScale: CGFloat {
        let rect = imageRect
        return rect.width > 0 ? rect.width / CGFloat(document.image.width) : 1
    }

    private func pixelPoint(_ viewPoint: CGPoint) -> CGPoint {
        let rect = imageRect
        let scale = displayScale
        let x = min(max(viewPoint.x, rect.minX), rect.maxX)
        let y = min(max(viewPoint.y, rect.minY), rect.maxY)
        return CGPoint(x: (x - rect.minX) / scale, y: (y - rect.minY) / scale)
    }

    override func layout() {
        super.layout()
        let rect = imageRect
        // The text field is placed in view points, so a resize commits it rather than letting it drift.
        if rect != lastImageRect { finishTextEditing() }
        lastImageRect = rect
        imageView.frame = rect
        inkView.frame = rect
        window?.invalidateCursorRects(for: self)
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        needsLayout = true
    }

    private func refresh() {
        inkView.needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func resetCursorRects() {
        addCursorRect(imageRect, cursor: document.tool == .text ? .iBeam : .crosshair)
    }

    // MARK: - Drawing

    private func drawInk(in context: CGContext) {
        let scale = displayScale
        context.scaleBy(x: scale, y: scale)
        AnnotationRenderer.draw(document.annotations + (draft.map { [$0] } ?? []), in: context)
    }

    // MARK: - Mouse

    override func mouseDown(with event: NSEvent) {
        if let finishingClick, finishingClick == event.eventNumber {
            self.finishingClick = nil
            return
        }
        if textField != nil {
            // A click elsewhere finishes the text being typed.
            finishTextEditing()
            window?.makeFirstResponder(self)
            return
        }
        window?.makeFirstResponder(self)
        let viewPoint = convert(event.locationInWindow, from: nil)
        let point = pixelPoint(viewPoint)
        let perPoint = 1 / displayScale
        dragStart = point
        switch document.tool {
        case .pen:
            draft = Annotation(shape: .pen([point]), color: document.color, size: OnScreen.pen * perPoint)
        case .highlighter:
            draft = Annotation(shape: .highlighter([point]), color: document.color, size: OnScreen.highlighter * perPoint)
        case .arrow:
            draft = Annotation(shape: .arrow(start: point, end: point), color: document.color, size: OnScreen.arrow * perPoint)
        case .rectangle:
            draft = Annotation(shape: .rectangle(CGRect(origin: point, size: .zero)), color: document.color,
                               size: OnScreen.rectangle * perPoint)
        case .text:
            dragStart = nil
            guard imageRect.contains(viewPoint) else { return }
            beginTextEditing(at: viewPoint)
        }
        refresh()
    }

    override func mouseDragged(with event: NSEvent) {
        guard var draft, let dragStart else { return }
        let point = pixelPoint(convert(event.locationInWindow, from: nil))
        switch draft.shape {
        case .pen, .highlighter:
            draft.append(point)
        case .arrow:
            draft.shape = .arrow(start: dragStart, end: point)
        case .rectangle:
            draft.shape = .rectangle(CGRect(x: min(dragStart.x, point.x), y: min(dragStart.y, point.y),
                                            width: abs(point.x - dragStart.x), height: abs(point.y - dragStart.y)))
        case .text:
            break
        }
        self.draft = draft
        refresh()
    }

    override func mouseUp(with event: NSEvent) {
        guard let finished = draft else { return }
        draft = nil
        dragStart = nil
        document.add(finished)
        refresh()
    }

    // MARK: - Text

    private func beginTextEditing(at viewPoint: CGPoint) {
        let scale = displayScale
        let field = NSTextField(string: "")
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = NSFont.boldSystemFont(ofSize: OnScreen.text)
        field.textColor = NSColor(cgColor: document.color.cgColor()) ?? .systemRed
        field.cell?.wraps = false
        field.cell?.isScrollable = true
        field.delegate = self
        field.placeholderString = "Type here"
        field.setAccessibilityLabel("Text to add")
        field.sizeToFit()
        let height = field.frame.height
        field.frame = CGRect(x: viewPoint.x, y: viewPoint.y - height / 2, width: max(field.frame.width, 80), height: height)
        addSubview(field)
        textField = field
        textSize = OnScreen.text / scale
        window?.makeFirstResponder(field)
    }

    /// Commits the text being typed, if any (Return, a click elsewhere, or before copying or saving).
    func finishTextEditing() {
        guard let field = textField else { return }
        textField = nil
        if let event = NSApp.currentEvent, event.type == .leftMouseDown { finishingClick = event.eventNumber }
        let string = field.stringValue
        // Where the text's first line starts, in the field, then in image pixels.
        let titleRect = field.cell?.titleRect(forBounds: field.bounds) ?? field.bounds
        let topLeft = convert(CGPoint(x: titleRect.minX + 2, y: titleRect.minY), from: field)
        field.delegate = nil
        field.removeFromSuperview()
        document.add(Annotation(shape: .text(string, origin: pixelPoint(topLeft)), color: document.color, size: textSize))
        if window?.firstResponder == nil || window?.firstResponder === window { window?.makeFirstResponder(self) }
    }

    private func cancelTextEditing() {
        guard let field = textField else { return }
        textField = nil
        field.delegate = nil
        field.removeFromSuperview()
        window?.makeFirstResponder(self)
    }

    func controlTextDidChange(_ obj: Notification) {
        guard let field = textField else { return }
        let width = field.frame.width
        field.sizeToFit()
        field.frame.size.width = max(field.frame.width + 8, 80, width)
    }

    func controlTextDidEndEditing(_ obj: Notification) {
        finishTextEditing()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            finishTextEditing()
            window?.makeFirstResponder(self)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            cancelTextEditing()
            return true
        default:
            return false
        }
    }

    // MARK: - Keyboard and menu actions

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option])
        if event.keyCode == 53 {
            draft = nil
            dragStart = nil
            refresh()
            return
        }
        if modifiers.isEmpty, let key = event.charactersIgnoringModifiers, let tool = AnnotationTool.forKey(key) {
            withMotion(motion) { document.tool = tool }
            return
        }
        super.keyDown(with: event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.capsLock, .numericPad, .function])
        if modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "s" {
            onSave()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    @objc func undo(_ sender: Any?) { document.undo() }
    @objc func redo(_ sender: Any?) { document.redo() }
    @objc func copy(_ sender: Any?) { onCopy() }
    @objc func saveDocument(_ sender: Any?) { onSave() }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(undo(_:)): document.history.canUndo
        case #selector(redo(_:)): document.history.canRedo
        default: true
        }
    }
}

/// A layer-only view that never takes the mouse, so clicks reach the canvas.
private final class PassThroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Draws the marks above the image (y-down, like the image's pixel coordinates).
private final class InkView: NSView {
    var draw: ((CGContext) -> Void)?

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clip(to: bounds)
        draw?(context)
    }
}
