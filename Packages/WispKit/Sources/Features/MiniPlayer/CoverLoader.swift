import BrowserCore
import CoreGraphics
import Foundation
import ImageIO

/// Fetches a song's cover (300 pixels) and picks its colors.
///
/// Where the cover's address comes from: Spotify's scripting when Wisp may use it, otherwise Spotify's public
/// oEmbed page for the song, which needs no account or permission. Nothing is cached on disk.
enum CoverLoader {
    struct Loaded: @unchecked Sendable {
        // CGImage is immutable once made, so handing it to the main actor is safe.
        let image: CGImage
        let palette: [PaletteColor]
    }

    static func load(trackID: String, known: URL?, session: URLSession) async -> Loaded? {
        var url = known
        if url == nil, let oEmbed = SpotifyArtwork.oEmbedURL(for: trackID),
           let (data, _) = try? await session.data(from: oEmbed),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let thumbnail = json["thumbnail_url"] as? String {
            url = URL(string: thumbnail)
        }
        guard let url, url.scheme == "https",
              let (data, _) = try? await session.data(from: SpotifyArtwork.smaller(url)) else { return nil }
        return await Task.detached { decode(data) }.value
    }

    private static func decode(_ data: Data) -> Loaded? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 320,
                       kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options) else { return nil }
        return Loaded(image: image, palette: palette(of: image))
    }

    /// Draws the cover at 8×8 and lets `CoverPalette` pick from those 64 pixels.
    private static func palette(of image: CGImage) -> [PaletteColor] {
        let side = 8
        var bytes = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? CoverPalette.colors(rgba: bytes, count: 4) : []
    }
}
