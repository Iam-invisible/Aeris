import CoreGraphics
import SwiftUI

/// The color a site's icon is mostly made of, for tinting its start-page tile.
///
/// Why: tiles tinted by their own icon make the start page feel made for you, without loading any page or
/// image beyond the favicon that's already cached. The icon is drawn into a 12 × 12 bitmap once, so it's cheap;
/// callers cache the result per site.
public enum FaviconTint {
    /// nil when the icon is (nearly) transparent. Colorful pixels count for more than grey ones, so a logo on
    /// a white square still gives the logo's color.
    public static func color(of image: CGImage) -> Color? {
        let side = 12
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return nil }
        var red = 0.0, green = 0.0, blue = 0.0, total = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let alpha = Double(pixels[index + 3]) / 255
            guard alpha > 0.1 else { continue }
            let r = Double(pixels[index]) / 255 / alpha
            let g = Double(pixels[index + 1]) / 255 / alpha
            let b = Double(pixels[index + 2]) / 255 / alpha
            let saturation = max(r, g, b) - min(r, g, b)
            let weight = alpha * (0.15 + saturation * 3)
            red += r * weight; green += g * weight; blue += b * weight; total += weight
        }
        guard total > 0.5 else { return nil }
        return Color(red: min(1, red / total), green: min(1, green / total), blue: min(1, blue / total))
    }
}
