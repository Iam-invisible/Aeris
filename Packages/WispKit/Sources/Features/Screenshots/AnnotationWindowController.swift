import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import UniformTypeIdentifiers

/// A window to mark up a capture, then copy, save or share it. Each capture gets its own window, which
/// keeps itself alive until it's closed (nothing else has to hold on to it).
@MainActor
public final class AnnotationWindowController: NSWindowController, NSWindowDelegate {
    /// Open editors. A window removes itself when it closes.
    private(set) static var open: [AnnotationWindowController] = []

    let editorDocument: AnnotationDocument
    let canvas: AnnotationCanvasView
    private let motion: MotionPreset
    private let shareAnchor = ShareAnchor()
    private var noticeTask: Task<Void, Never>?

    /// Opens a new window. `suggestedName` is used for Save (e.g. "Wikipedia 2026-11-29 at 14.02.11").
    public static func show(image: CGImage, suggestedName: String, motion: MotionPreset) {
        let controller = AnnotationWindowController(image: image, suggestedName: suggestedName, motion: motion)
        open.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        controller.window?.makeFirstResponder(controller.canvas)
    }

    private init(image: CGImage, suggestedName: String, motion: MotionPreset) {
        let document = AnnotationDocument(image: image, suggestedName: ScreenshotFileName.sanitized(suggestedName))
        let canvas = AnnotationCanvasView(document: document, motion: motion)
        self.editorDocument = document
        self.canvas = canvas
        self.motion = motion

        let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.contentSize(for: image)),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = document.suggestedName
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(white: 0.11, alpha: 1)
        window.minSize = CGSize(width: 640, height: 360)
        window.tabbingMode = .disallowed
        super.init(window: window)

        let actions = AnnotationEditorActions(copy: { [weak self] in self?.copyImage() },
                                              save: { [weak self] in self?.saveImage() },
                                              share: { [weak self] in self?.shareImage() })
        canvas.onCopy = actions.copy
        canvas.onSave = actions.save
        window.contentView = NSHostingView(rootView: AnnotationEditorView(document: document, canvas: canvas, motion: motion,
                                                                          actions: actions, shareAnchor: shareAnchor)
            .wispControls()
            .environment(\.wispMotion, motion)
            .tint(WispPalette.accent))
        window.delegate = self
        window.center()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    public func windowWillClose(_ notification: Notification) {
        noticeTask?.cancel()
        Self.open.removeAll { $0 === self }
    }

    /// The window fits the image at its natural size, up to 80% of the screen, plus room for the toolbar.
    private static func contentSize(for image: CGImage) -> CGSize {
        let screen = NSScreen.main
        let scale = screen?.backingScaleFactor ?? 2
        let visible = screen?.visibleFrame.size ?? CGSize(width: 1440, height: 900)
        let limit = CGSize(width: visible.width * 0.8, height: visible.height * 0.8)
        // Side padding, and title bar + toolbar + spacing + bottom padding.
        let chrome = CGSize(width: 32, height: 28 + 4 + 38 + 12 + 16)
        let natural = CGSize(width: CGFloat(image.width) / scale, height: CGFloat(image.height) / scale)
        let fit = min(1, (limit.width - chrome.width) / max(natural.width, 1), (limit.height - chrome.height) / max(natural.height, 1))
        let width = min(max(natural.width * fit + chrome.width, 640), max(limit.width, 640))
        let height = min(max(natural.height * fit + chrome.height, 360), max(limit.height, 360))
        return CGSize(width: width.rounded(), height: height.rounded())
    }

    // MARK: - Copy, save, share

    private func exportPNG() -> Data? {
        canvas.finishTextEditing()
        guard let image = editorDocument.rendered() else { return nil }
        return AnnotationRenderer.pngData(image)
    }

    private func copyImage() {
        guard let png = exportPNG() else { return showNotice("Couldn't copy the image") }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setData(png, forType: .png)
        showNotice("Copied to clipboard")
    }

    private func saveImage() {
        guard let window, window.attachedSheet == nil else { return }
        canvas.finishTextEditing()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.nameFieldStringValue = editorDocument.suggestedName + ".png"
        Task { @MainActor [weak self] in
            let response = await panel.beginSheetModal(for: window)
            guard response == .OK, let url = panel.url, let self else { return }
            guard let png = self.exportPNG() else { return self.showNotice("Couldn't save the image") }
            do {
                try png.write(to: url, options: .atomic)
                self.showNotice("Saved")
            } catch {
                _ = await WispAlertCenter.run(WispAlert("Couldn't save the image", message: error.localizedDescription,
                                                        actions: [.init("OK", role: .primary)]), in: window)
            }
        }
    }

    private func shareImage() {
        guard let png = exportPNG() else { return showNotice("Couldn't share the image") }
        do {
            let folder = FileManager.default.temporaryDirectory.appending(path: "Wisp Screenshots", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appending(path: editorDocument.suggestedName + ".png", directoryHint: .notDirectory)
            try png.write(to: url, options: .atomic)
            guard let anchor = shareAnchor.view ?? window?.contentView, let window = anchor.window else { return }
            let frame = anchor.convert(anchor.bounds, to: nil)
            WispMenuCenter.show(WispShare.items(for: [url], moreFrom: (anchor, anchor.bounds)),
                                at: CGPoint(x: frame.minX, y: frame.minY - 4), in: window)
        } catch {
            showNotice("Couldn't share the image")
        }
    }

    private func showNotice(_ text: String) {
        noticeTask?.cancel()
        withMotion(motion) { editorDocument.notice = text }
        noticeTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled, let self else { return }
            withMotion(self.motion) { self.editorDocument.notice = nil }
        }
    }
}
