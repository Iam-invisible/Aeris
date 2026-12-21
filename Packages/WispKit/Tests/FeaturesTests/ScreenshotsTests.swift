import AppKit
import CoreGraphics
import Foundation
import Testing
import WebKit
@testable import Screenshots

/// Reads RGBA pixels out of a `CGImage` (redrawn into a known sRGB layout).
private struct PixelReader {
    let width: Int
    let height: Int
    private let bytes: [UInt8]

    init(_ image: CGImage) {
        let width = image.width
        let height = image.height
        self.width = width
        self.height = height
        var buffer = [UInt8](repeating: 0, count: width * height * 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        buffer.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                    bytesPerRow: width * 4, space: space,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        bytes = buffer
    }

    /// The pixel at (x, y) with a top-left origin.
    func rgba(_ x: Int, _ y: Int) -> (r: UInt8, g: UInt8, b: UInt8, a: UInt8) {
        let index = (y * width + x) * 4
        return (bytes[index], bytes[index + 1], bytes[index + 2], bytes[index + 3])
    }

    func isRed(_ x: Int, _ y: Int) -> Bool {
        let p = rgba(x, y)
        return p.r > 230 && p.g < 30 && p.b < 30
    }

    func isWhite(_ x: Int, _ y: Int) -> Bool {
        let p = rgba(x, y)
        return p.r > 240 && p.g > 240 && p.b > 240
    }
}

private func whiteImage(width: Int, height: Int) -> CGImage {
    let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()!
}

@Suite("Screenshot annotations")
struct AnnotationTests {
    @Test func exportBurnsInARedRectangleAtFullSize() throws {
        let image = whiteImage(width: 400, height: 300)
        // Top-left origin: the rectangle's top edge is 50 px from the top.
        let rectangle = Annotation(shape: .rectangle(CGRect(x: 100, y: 50, width: 200, height: 100)),
                                   color: .red, size: 10)
        let output = try #require(AnnotationRenderer.render(image, annotations: [rectangle]))
        #expect(output.width == 400)
        #expect(output.height == 300)

        let pixels = PixelReader(output)
        #expect(pixels.isRed(100, 100))   // left edge
        #expect(pixels.isRed(300, 100))   // right edge
        #expect(pixels.isRed(200, 50))    // top edge (proves y grows down)
        #expect(pixels.isRed(200, 150))   // bottom edge
        #expect(pixels.isWhite(200, 100)) // inside is untouched
        #expect(pixels.isWhite(10, 10))   // outside too
        #expect(pixels.isWhite(200, 250))
    }

    @Test func exportWithoutMarksKeepsTheImage() throws {
        let output = try #require(AnnotationRenderer.render(whiteImage(width: 64, height: 32), annotations: []))
        #expect(output.width == 64 && output.height == 32)
        #expect(PixelReader(output).isWhite(31, 15))
        let png = try #require(AnnotationRenderer.pngData(output))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    @Test func penAndTextMarksDrawSomething() throws {
        let image = whiteImage(width: 200, height: 200)
        let pen = Annotation(shape: .pen([CGPoint(x: 20, y: 20), CGPoint(x: 60, y: 20), CGPoint(x: 100, y: 20)]),
                             color: .red, size: 8)
        let text = Annotation(shape: .text("Hi", origin: CGPoint(x: 20, y: 100)), color: .red, size: 60)
        let output = try #require(AnnotationRenderer.render(image, annotations: [pen, text]))
        let pixels = PixelReader(output)
        #expect(pixels.isRed(60, 20))
        let textHasRed = (100..<170).contains { y in (20..<120).contains { x in pixels.isRed(x, y) } }
        #expect(textHasRed)
        // Text grows down from its origin, so nothing is drawn above it.
        #expect((40..<95).allSatisfy { y in (0..<200).allSatisfy { x in !pixels.isRed(x, y) } })
    }

    @Test func undoAndRedo() {
        let first = Annotation(shape: .rectangle(CGRect(x: 0, y: 0, width: 10, height: 10)), color: .red, size: 2)
        let second = Annotation(shape: .arrow(start: .zero, end: CGPoint(x: 50, y: 50)), color: .blue, size: 2)
        var history = AnnotationHistory()
        #expect(!history.canUndo && !history.canRedo)

        history.add(first)
        history.add(second)
        #expect(history.annotations == [first, second])
        #expect(history.canUndo && !history.canRedo)

        history.undo()
        #expect(history.annotations == [first])
        #expect(history.canRedo)
        history.undo()
        #expect(history.annotations.isEmpty)
        #expect(!history.canUndo)
        history.undo() // nothing left: no change
        #expect(history.annotations.isEmpty)

        history.redo()
        #expect(history.annotations == [first])
        history.redo()
        #expect(history.annotations == [first, second])
        #expect(!history.canRedo)

        // A new mark after an undo drops the redo branch.
        history.undo()
        let third = Annotation(shape: .pen([.zero]), color: .green, size: 3)
        history.add(third)
        #expect(history.annotations == [first, third])
        #expect(!history.canRedo)

        history.removeAll()
        #expect(history.annotations.isEmpty)
        history.undo()
        #expect(history.annotations == [first, third])
    }

    @Test func tinyMarksAreDropped() {
        #expect(!Annotation(shape: .rectangle(CGRect(x: 5, y: 5, width: 1, height: 1)), color: .red, size: 2).isMeaningful)
        #expect(!Annotation(shape: .arrow(start: .zero, end: CGPoint(x: 1, y: 1)), color: .red, size: 2).isMeaningful)
        #expect(!Annotation(shape: .text("  ", origin: .zero), color: .red, size: 12).isMeaningful)
        #expect(Annotation(shape: .pen([.zero]), color: .red, size: 2).isMeaningful)
    }

    @Test func toolKeys() {
        #expect(AnnotationTool.forKey("p") == .pen)
        #expect(AnnotationTool.forKey("H") == .highlighter)
        #expect(AnnotationTool.forKey("a") == .arrow)
        #expect(AnnotationTool.forKey("r") == .rectangle)
        #expect(AnnotationTool.forKey("t") == .text)
        #expect(AnnotationTool.forKey("x") == nil)
        #expect(AnnotationTool.forKey("pa") == nil)
    }

    @Test func fileNames() {
        let date = Date(timeIntervalSince1970: 1_795_960_931) // 2026-11-29 14:02:11 UTC
        let utc = TimeZone(identifier: "UTC")!
        #expect(ScreenshotFileName.suggested(title: "Wikipedia", date: date, timeZone: utc) == "Wikipedia 2026-11-29 at 14.02.11")
        #expect(ScreenshotFileName.suggested(title: "  ", date: date, timeZone: utc) == "Screenshot 2026-11-29 at 14.02.11")
        #expect(ScreenshotFileName.sanitized("a/b: c") == "a-b- c")
        #expect(ScreenshotFileName.sanitized("...") == "Screenshot")
    }
}

/// Captures from a real off-screen web view.
@MainActor
@Suite("Page capture")
struct PageCaptureTests {
    func makeWebView() async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 800, height: 600), configuration: configuration)
        let html = """
        <!doctype html><html><head><style>
          html, body { margin: 0; }
          #top { height: 1000px; background: rgb(255, 0, 0); }
          #middle { height: 1000px; background: rgb(0, 255, 0); }
          #bottom { height: 1000px; background: rgb(0, 0, 255); }
        </style></head><body><div id="top"></div><div id="middle"></div><div id="bottom"></div></body></html>
        """
        webView.loadHTMLString(html, baseURL: URL(string: "https://capture.test/")!)
        for _ in 0..<250 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(150))
        return webView
    }

    @Test func fullPageIsTallerThanTheVisibleArea() async throws {
        let webView = try await makeWebView()
        let scale = PageCapture.backingScale(for: webView)
        let visible = try await PageCapture.visibleArea(of: webView)
        let full = try await PageCapture.fullPage(of: webView)

        #expect(visible.width == Int(800 * scale))
        #expect(visible.height == Int(600 * scale))
        #expect(full.height > visible.height)
        #expect(abs(full.height - Int(3000 * scale)) <= Int(scale) * 2)
        // The page's width: the view's, less a scroll bar when macOS shows them all the time.
        #expect(full.width <= Int(800 * scale) && full.width >= Int(760 * scale), "\(full.width)")

        // Top of the page is red, the bottom blue: the whole page is in there, in order.
        let pixels = PixelReader(full)
        let top = pixels.rgba(pixels.width / 2, 10)
        let bottom = pixels.rgba(pixels.width / 2, pixels.height - 10)
        #expect(top.r > 200 && top.b < 60)
        #expect(bottom.b > 200 && bottom.r < 60)
    }

    @Test func areaHasTheRequestedSize() async throws {
        let webView = try await makeWebView()
        let scale = PageCapture.backingScale(for: webView)
        let image = try await PageCapture.area(CGRect(x: 100, y: 50, width: 200, height: 120), of: webView)
        #expect(image.width == Int(200 * scale))
        #expect(image.height == Int(120 * scale))
        // The visible part of the page is the red block.
        let center = PixelReader(image).rgba(image.width / 2, image.height / 2)
        #expect(center.r > 200 && center.g < 60)
    }

    @Test func areaOutsideTheViewIsAnError() async throws {
        let webView = try await makeWebView()
        await #expect(throws: PageCaptureError.emptyArea) {
            _ = try await PageCapture.area(CGRect(x: 900, y: 900, width: 50, height: 50), of: webView)
        }
    }

    @Test func tallPagesAreCappedWhenRasterized() async throws {
        let webView = try await makeWebView()
        let data = try await webView.pdf(configuration: WKPDFConfiguration())
        let image = try PDFRasterizer.rasterize(data, scale: 2, maxPixels: 1_000)
        #expect(image.height == 1_000)
        // 800 pt wide (less any scroll bar) × 1000 / 3000.
        #expect((250...268).contains(image.width), "\(image.width)")
    }
}

/// The AppKit pieces, driven with synthetic mouse events in real (unshown) windows.
@MainActor
@Suite("Screenshot windows")
struct ScreenshotWindowTests {
    func mouse(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                           context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
    }

    @Test func areaSelectionReportsATopLeftRectInTheViewsCoordinates() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        let target = NSView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        window.contentView?.addSubview(target)
        var result: CGRect?? = .none
        AreaSelection.begin(over: target) { result = .some($0) }
        let overlay = try #require(window.contentView?.subviews.last as? AreaSelectionOverlay)
        window.contentView?.layoutSubtreeIfNeeded()

        // Window coordinates are y-up: this drags from (50, 250) to (150, 200).
        overlay.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 50, y: 250), in: window))
        overlay.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: 150, y: 200), in: window))
        overlay.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 150, y: 200), in: window))
        #expect(result == .some(CGRect(x: 50, y: 50, width: 100, height: 50)))
        #expect(overlay.superview == nil)
    }

    @Test func areaSelectionCancelsOnAClick() throws {
        _ = NSApplication.shared
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 200, height: 200), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        let target = NSView(frame: window.contentView!.bounds)
        window.contentView?.addSubview(target)
        var result: CGRect?? = .none
        AreaSelection.begin(over: target) { result = .some($0) }
        let overlay = try #require(window.contentView?.subviews.last as? AreaSelectionOverlay)
        overlay.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: 20, y: 20), in: window))
        overlay.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: 21, y: 20), in: window))
        #expect(result == .some(nil))
    }

    @Test func drawingARectangleInTheEditorMarksTheExport() throws {
        _ = NSApplication.shared
        AnnotationWindowController.show(image: whiteImage(width: 800, height: 600), suggestedName: "Test: page",
                                        motion: .off)
        let controller = try #require(AnnotationWindowController.open.last)
        let window = try #require(controller.window)
        defer { window.close() }
        #expect(window.title == "Test- page")
        window.contentView?.layoutSubtreeIfNeeded()
        let canvas = controller.canvas
        canvas.layoutSubtreeIfNeeded()
        #expect(canvas.bounds.width > 0)

        controller.editorDocument.tool = .rectangle
        // Drag across the middle of the canvas.
        let center = canvas.convert(CGPoint(x: canvas.bounds.midX, y: canvas.bounds.midY), to: nil)
        canvas.mouseDown(with: mouse(.leftMouseDown, at: CGPoint(x: center.x - 60, y: center.y - 40), in: window))
        canvas.mouseDragged(with: mouse(.leftMouseDragged, at: CGPoint(x: center.x + 60, y: center.y + 40), in: window))
        canvas.mouseUp(with: mouse(.leftMouseUp, at: CGPoint(x: center.x + 60, y: center.y + 40), in: window))
        #expect(controller.editorDocument.annotations.count == 1)

        let output = try #require(controller.editorDocument.rendered())
        #expect(output.width == 800 && output.height == 600)
        let pixels = PixelReader(output)
        let anyRed = (0..<600).contains { y in pixels.isRed(400, y) }
        #expect(anyRed)
        #expect(pixels.isWhite(400, 300)) // the middle of the rectangle stays clear

        controller.editorDocument.undo()
        #expect(controller.editorDocument.annotations.isEmpty)
    }
}
