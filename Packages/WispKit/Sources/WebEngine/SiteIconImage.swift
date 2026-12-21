import AppKit
import ImageIO
import UniformTypeIdentifiers

/// Decode the largest real icon in an ICO container. Only vectors are rendered above their intrinsic size.
@MainActor
enum SiteIconImage {
    static let limit = 256

    static func decode(_ data: Data) -> CGImage? {
        guard !data.isEmpty, data.count <= 4 * 1024 * 1024 else { return nil }
        if let source = CGImageSourceCreateWithData(data as CFData, nil),
           let type = CGImageSourceGetType(source) as String?, type != UTType.svg.identifier {
            // Multiple frames of an animated image are not alternative resolutions.
            let count = type == UTType.ico.identifier ? min(CGImageSourceGetCount(source), 64) : 1
            var entries: [(index: Int, size: Int)] = []
            for index in 0..<count {
                guard let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
                      let w = info[kCGImagePropertyPixelWidth] as? Int,
                      let h = info[kCGImagePropertyPixelHeight] as? Int,
                      min(w, h) > 1, max(w, h) <= 8192 else { continue }
                entries.append((index, min(w, h)))
            }
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                           kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: limit,
                           kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            for entry in entries.sorted(by: { $0.size > $1.size }) {
                if let image = CGImageSourceCreateThumbnailAtIndex(source, entry.index, options) { return image }
            }
            return nil
        }
        guard String(decoding: data.prefix(2048), as: UTF8.self).contains("<svg"),
              let vector = NSImage(data: data), vector.isValid, vector.size.width > 0, vector.size.height > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: limit, pixelsHigh: limit,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        let side = CGFloat(limit)
        let scale = side / max(vector.size.width, vector.size.height)
        let w = vector.size.width * scale, h = vector.size.height * scale
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        vector.draw(in: NSRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h),
                    from: .zero, operation: .copy, fraction: 1)
        return bitmap.cgImage
    }
}
