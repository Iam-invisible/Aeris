import CoreGraphics
import Foundation

/// Turns WebKit's PDF of a page into one tall bitmap. Pure Core Graphics, so it runs off the main actor
/// (a full page can be tens of megapixels).
enum PDFRasterizer {
    /// Renders every page of `data` top to bottom at `scale` pixels per point, scaled down further if the
    /// result would be taller (or wider) than `maxPixels`.
    static func rasterize(_ data: Data, scale: CGFloat, maxPixels: CGFloat) throws -> CGImage {
        guard let provider = CGDataProvider(data: data as CFData),
              let document = CGPDFDocument(provider), document.numberOfPages > 0
        else { throw PageCaptureError.pageImageFailed }
        let pages = (1...document.numberOfPages).compactMap { document.page(at: $0) }
        let boxes = pages.map { $0.getBoxRect(.cropBox) }
        let width = boxes.map(\.width).max() ?? 0
        let height = boxes.reduce(0) { $0 + $1.height }
        guard width > 0, height > 0 else { throw PageCaptureError.pageImageFailed }

        let factor = min(scale, maxPixels / height, maxPixels / width)
        let pixelWidth = max(1, Int((width * factor).rounded()))
        let pixelHeight = max(1, Int((height * factor).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw PageCaptureError.pageImageFailed }

        // Pages without a background would otherwise come out transparent.
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        context.interpolationQuality = .high

        // Core Graphics is y-up, so the first page goes at the top.
        var top = height
        for (page, box) in zip(pages, boxes) {
            top -= box.height
            context.saveGState()
            context.scaleBy(x: factor, y: factor)
            context.translateBy(x: -box.minX, y: top - box.minY)
            context.drawPDFPage(page)
            context.restoreGState()
        }
        guard let image = context.makeImage() else { throw PageCaptureError.pageImageFailed }
        return image
    }
}
