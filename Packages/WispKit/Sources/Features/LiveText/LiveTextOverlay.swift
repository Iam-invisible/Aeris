import AppKit
import Vision
import VisionKit
import WebKit

/// Text in images and paused videos: right-click ▸ Select Text in Image lays macOS's Live Text over the picture,
/// right where it is on the page, so you can select and copy its words.
///
/// How: the picture's spot on the page is snapshotted (what you see, so a paused video's frame works too), analysed
/// on the Mac by VisionKit's `ImageAnalyzer`, and shown in an `ImageAnalysisOverlayView` on top of the page. The
/// analyser and the overlay are made only when you ask, and go away when you press Escape, click elsewhere or scroll.
/// Some Macs can't run Live Text's detailed model (it fails quietly and finds nothing); then Vision's quick reader
/// gets the words and they're offered to copy, without selection on the picture.


@MainActor
public final class LiveTextOverlay {
    public enum Outcome: Equatable, Sendable {
        case shown, textOnly, noText, unsupported, failed
    }

    public static let shared = LiveTextOverlay()

    private var analyzer: ImageAnalyzer?
    private var container: NSView?
    private var monitors: [Any] = []
    /// Text found in the picture on screen now (for "Copy all text").
    public private(set) var currentText: String?
    /// True while the text can be selected on the picture itself (false when only its words could be read).
    public private(set) var isSelectable = false
    /// Called when the overlay is shown or hidden (for a "Copy all text" chip).
    public var onChange: (@MainActor (String?) -> Void)?

    public static var isSupported: Bool { ImageAnalyzer.isSupported }

    /// Selects text in the image or video at `point` (the web view's coordinates, where the menu opened).
    public func show(at point: CGPoint, in webView: WKWebView) async -> Outcome {
        guard ImageAnalyzer.isSupported else { return .unsupported }
        dismiss()
        guard let rect = await Self.mediaRect(at: point, in: webView), rect.width > 8, rect.height > 8 else { return .failed }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.afterScreenUpdates = true
        guard let image = try? await webView.takeSnapshot(configuration: configuration) else { return .failed }
        let analyzer = analyzer ?? ImageAnalyzer()
        self.analyzer = analyzer
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return .failed }
        let analysis = await Self.analyze(cgImage, with: analyzer, timeout: .seconds(3))
        guard let analysis, analysis.hasResults(for: .text) else {
            guard let text = await Self.quickText(in: cgImage), !text.isEmpty else { return .noText }
            showTextOnly(text)
            return .textOnly
        }
        present(image: image, analysis: analysis, rect: rect, in: webView)
        return .shown
    }

    /// Recognize the visible labels of a graph without attaching an overlay or sending its image to chat.
    public static func labels(at point: CGPoint, in webView: WKWebView) async -> String? {
        guard let rect = await mediaRect(at: point, in: webView), rect.width > 8, rect.height > 8 else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        guard let image = try? await webView.takeSnapshot(configuration: configuration),
              let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        return await quickText(in: cg)
    }

    /// Takes the overlay away.
    public func dismiss() {
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        container?.removeFromSuperview()
        container = nil
        isSelectable = false
        if currentText != nil {
            currentText = nil
            onChange?(nil)
        }
    }

    /// Frees the analyser too (the feature was turned off).
    public func reset() {
        dismiss()
        analyzer = nil
    }

    private func present(image: NSImage, analysis: ImageAnalysis, rect: CGRect, in webView: WKWebView) {
        let frame = webView.isFlipped ? rect : CGRect(x: rect.minX, y: webView.bounds.height - rect.maxY,
                                                       width: rect.width, height: rect.height)
        let box = NSView(frame: frame)
        box.wantsLayer = true
        box.layer?.cornerRadius = 4
        box.layer?.borderWidth = 2
        box.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.8).cgColor
        let imageView = NSImageView(frame: box.bounds)
        imageView.image = image
        imageView.imageScaling = .scaleAxesIndependently
        imageView.autoresizingMask = [.width, .height]
        let overlay = ImageAnalysisOverlayView(frame: box.bounds)
        overlay.autoresizingMask = [.width, .height]
        overlay.trackingImageView = imageView
        overlay.preferredInteractionTypes = .textSelection
        overlay.selectableItemsHighlighted = true
        overlay.analysis = analysis
        box.addSubview(imageView)
        box.addSubview(overlay)
        webView.addSubview(box)
        container = box
        isSelectable = true
        currentText = analysis.transcript
        onChange?(analysis.transcript)
        watchForDismissal(of: box, in: webView)
    }

    private func showTextOnly(_ text: String) {
        currentText = text
        isSelectable = false
        onChange?(text)
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event } // Escape
            MainActor.assumeIsolated { self?.dismiss() }
            return nil
        }
        monitors = [keys].compactMap { $0 }
    }

    /// Live Text's analysis, or nil if it fails or takes longer than `timeout`. Where its model can't run it can take
    /// half a minute to give up, and nobody waits that long after choosing a menu item.
    private static func analyze(_ image: CGImage, with analyzer: ImageAnalyzer, timeout: Duration) async -> ImageAnalysis? {
        // Main-actor only: whichever of the two tasks below finishes first resumes; the other is ignored.
        @MainActor final class Race {
            var continuation: CheckedContinuation<ImageAnalysis?, Never>?
            func finish(_ analysis: sending ImageAnalysis?) {
                continuation?.resume(returning: analysis)
                continuation = nil
            }
        }
        let race = Race()
        return await withCheckedContinuation { continuation in
            race.continuation = continuation
            let work = Task { @MainActor in
                let analysis = try? await analyzer.analyze(image, orientation: .up,
                                                           configuration: ImageAnalyzer.Configuration([.text]))
                race.finish(analysis)
            }
            Task { @MainActor in
                try? await Task.sleep(for: timeout)
                work.cancel()
                race.finish(nil)
            }
        }
    }

    /// The words in the picture, read with Vision's quick recogniser (off the main thread).
    private static func quickText(in image: CGImage) async -> String? {
        await Task.detached(priority: .userInitiated) {
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .fast
            request.usesLanguageCorrection = true
            guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return nil }
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        }.value
    }

    private func watchForDismissal(of box: NSView, in webView: WKWebView) {
        let keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53 else { return event } // Escape
            MainActor.assumeIsolated { self?.dismiss() }
            return nil
        }
        let clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self, weak box] event in
            MainActor.assumeIsolated {
                guard let box, box.window === event.window else { return }
                let point = box.convert(event.locationInWindow, from: nil)
                if !box.bounds.contains(point) { self?.dismiss() }
            }
            return event
        }
        let scrolls = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self, weak webView] event in
            MainActor.assumeIsolated {
                guard let webView, event.window === webView.window else { return }
                self?.dismiss()
            }
            return event
        }
        monitors = [keys, clicks, scrolls].compactMap { $0 }
    }

    /// The on-screen rectangle (web view points) of the image, video or canvas at `point`; a playing video is
    /// paused first, so its frame holds still.
    private static func mediaRect(at point: CGPoint, in webView: WKWebView) async -> CGRect? {
        let scale = webView.pageZoom * webView.magnification
        let y = webView.isFlipped ? point.y : webView.bounds.height - point.y
        let script = """
        const hit = document.elementsFromPoint(x, y).find(e => /^(IMG|VIDEO|CANVAS|PICTURE|SVG)$/i.test(e.tagName))
          || (document.elementFromPoint(x, y) || document.body).closest("img, video, canvas, picture");
        if (!hit) return null;
        const el = hit.tagName === "PICTURE" ? (hit.querySelector("img") || hit) : hit;
        if (el.tagName === "VIDEO" && !el.paused) el.pause();
        const r = el.getBoundingClientRect();
        const left = Math.max(r.left, 0), top = Math.max(r.top, 0);
        const right = Math.min(r.right, innerWidth), bottom = Math.min(r.bottom, innerHeight);
        return [left, top, right - left, bottom - top];
        """
        guard let value = try? await webView.callAsyncJavaScript(
            script, arguments: ["x": point.x / scale, "y": y / scale], contentWorld: .defaultClient),
              let numbers = value as? [NSNumber], numbers.count == 4 else { return nil }
        let r = numbers.map { CGFloat($0.doubleValue) * scale }
        return CGRect(x: r[0], y: r[1], width: r[2], height: r[3])
    }
}
