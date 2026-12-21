import AppKit
import CoreGraphics
import WebKit

/// Takes pictures of a web page: what's on screen, the whole page, or a selected rectangle. Everything
/// comes back as a `CGImage` at the screen's backing scale, ready for the annotation editor.
public enum PageCapture {
    /// The tallest (and widest) full-page image we make. Taller pages are scaled down to fit, which keeps
    /// memory bounded (16 384 px tall at 1 600 px wide is about 100 MB while it's being drawn).
    public static let maximumPixelLength: CGFloat = 16_384

    /// What's on screen in the web view.
    @MainActor public static func visibleArea(of webView: WKWebView) async throws -> CGImage {
        try await snapshot(webView.bounds, of: webView)
    }

    /// The whole page, top to bottom. WebKit draws the full content as a PDF (vector, so nothing has to
    /// scroll), and we rasterize it at the screen's backing scale.
    @MainActor public static func fullPage(of webView: WKWebView) async throws -> CGImage {
        let data = try await webView.pdf(configuration: WKPDFConfiguration())
        let scale = backingScale(for: webView)
        let maxPixels = maximumPixelLength
        return try await Task.detached(priority: .userInitiated) {
            try PDFRasterizer.rasterize(data, scale: scale, maxPixels: maxPixels)
        }.value
    }

    /// A rectangle in the web view's own coordinates (points, top-left origin, as `WKSnapshotConfiguration.rect`).
    /// Parts outside the view are left out.
    @MainActor public static func area(_ rect: CGRect, of webView: WKWebView) async throws -> CGImage {
        let clipped = rect.standardized.intersection(webView.bounds)
        guard !clipped.isNull, clipped.width >= 1, clipped.height >= 1 else { throw PageCaptureError.emptyArea }
        return try await snapshot(clipped, of: webView)
    }

    /// Pixels per point for captures of this view: its window's, else the main screen's.
    @MainActor static func backingScale(for view: NSView) -> CGFloat {
        view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
    }

    @MainActor private static func snapshot(_ rect: CGRect, of webView: WKWebView) async throws -> CGImage {
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.afterScreenUpdates = true
        configuration.snapshotWidth = NSNumber(value: Double(rect.width))
        let image = try await webView.takeSnapshot(configuration: configuration)
        let scale = backingScale(for: webView)
        let pixelWidth = max(1, Int((rect.width * scale).rounded()))
        let pixelHeight = max(1, Int((rect.height * scale).rounded()))
        guard let cgImage = bitmap(from: image, width: pixelWidth, height: pixelHeight) else {
            throw PageCaptureError.snapshotFailed
        }
        return cgImage
    }

    /// The snapshot's bitmap at exactly `width` × `height` pixels. WebKit usually hands back a bitmap at
    /// that size already; otherwise (an off-screen view, a different scale) it's redrawn to fit.
    @MainActor private static func bitmap(from image: NSImage, width: Int, height: Int) -> CGImage? {
        let reps = image.representations.compactMap { $0 as? NSBitmapImageRep }
        if let rep = reps.first(where: { $0.pixelsWide == width && $0.pixelsHigh == height }), let cgImage = rep.cgImage {
            return cgImage
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.interpolationQuality = .high
        let target = CGRect(x: 0, y: 0, width: width, height: height)
        var proposed = target
        if let source = image.cgImage(forProposedRect: &proposed, context: nil, hints: nil) {
            context.draw(source, in: target)
        } else {
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
            image.draw(in: target, from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
        }
        return context.makeImage()
    }
}
