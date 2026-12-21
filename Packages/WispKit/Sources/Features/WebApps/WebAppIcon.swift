import AppKit
import ImageIO
import UniformTypeIdentifiers
import WebKit

/// The icon for a new web app: the site's own large icon (apple-touch-icon, the web manifest's icons, or a
/// sized favicon) on the Mac's rounded-square app shape, or the name's first letter when the site has none.
@MainActor
public enum WebAppIcon {
    /// The best icon the page offers, drawn as a 1024×1024 app icon.
    public static func make(for webView: WKWebView, name: String, tint: NSColor) async -> CGImage? {
        if let url = await bestIconURL(in: webView),
           let (data, response) = try? await URLSession.shared.data(from: url),
           (response as? HTTPURLResponse)?.statusCode ?? 200 < 400,
           let image = NSImage(data: data), image.isValid {
            return render(image: image, letter: nil, tint: tint)
        }
        return render(image: nil, letter: name.first.map { String($0).uppercased() } ?? "W", tint: tint)
    }

    /// Asks the page for its icons and picks the largest square-ish one.
    private static func bestIconURL(in webView: WKWebView) async -> URL? {
        let script = """
        const out = [];
        for (const link of document.querySelectorAll('link[rel~="apple-touch-icon"], link[rel~="apple-touch-icon-precomposed"]')) {
          out.push({ href: link.href, size: parseInt((link.sizes && link.sizes.value) || "180", 10) || 180, touch: true });
        }
        for (const link of document.querySelectorAll('link[rel~="icon"]')) {
          const size = parseInt((link.sizes && link.sizes.value) || "0", 10) || 0;
          out.push({ href: link.href, size: size, touch: false });
        }
        const manifest = document.querySelector('link[rel="manifest"]');
        if (manifest) {
          try {
            const response = await fetch(manifest.href, { credentials: "omit" });
            const json = await response.json();
            for (const icon of (json.icons || [])) {
              const size = Math.max(...String(icon.sizes || "0").split(/\\s+/).map(s => parseInt(s, 10) || 0));
              if (!String(icon.type || "").includes("svg")) out.push({ href: new URL(icon.src, manifest.href).href, size, touch: false });
            }
          } catch (e) {}
        }
        return out;
        """
        let found = (try? await webView.callAsyncJavaScript(script, arguments: [:], in: nil, contentWorld: .defaultClient))
            as? [[String: Any]] ?? []
        let candidates = found.compactMap { entry -> (URL, Int)? in
            guard let href = entry["href"] as? String, let url = URL(string: href),
                  ["http", "https"].contains(url.scheme?.lowercased()), !href.lowercased().hasSuffix(".svg") else { return nil }
            return (url, (entry["size"] as? Int) ?? 0)
        }
        if let best = candidates.filter({ $0.1 >= 64 }).max(by: { $0.1 < $1.1 }) { return best.0 }
        return nil
    }

    /// The app shape from Apple's icon grid: an 824-point rounded square, centered on a 1024 canvas.
    public static func render(image: NSImage?, letter: String?, tint: NSColor) -> CGImage? {
        let size = 1024
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: NSColor.black.withAlphaComponent(0.3).cgColor)
        context.addPath(shape)
        context.setFillColor(letter == nil ? NSColor.white.cgColor : tint.cgColor)
        context.fillPath()
        context.restoreGState()
        context.addPath(shape)
        context.clip()
        let graphics = NSGraphicsContext(cgContext: context, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphics
        if let image {
            // Small icons get a margin on the white tile; large square ones fill it.
            let fills = image.size.width >= 144 && abs(image.size.width - image.size.height) < 2
            image.draw(in: fills ? tile : tile.insetBy(dx: 150, dy: 150), from: .zero, operation: .sourceOver, fraction: 1)
        } else if let letter {
            let font = NSFont.systemFont(ofSize: 480, weight: .semibold)
            let text = NSAttributedString(string: letter, attributes: [.font: font, .foregroundColor: NSColor.white])
            let bounds = text.size()
            text.draw(at: NSPoint(x: tile.midX - bounds.width / 2, y: tile.midY - bounds.height / 2))
        }
        NSGraphicsContext.restoreGraphicsState()
        return context.makeImage()
    }

    /// An .icns file with the sizes macOS asks for.
    nonisolated static func icnsData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        let sizes = [1024, 512, 256, 128, 64, 32, 16]
        guard let destination = CGImageDestinationCreateWithData(data, UTType.icns.identifier as CFString,
                                                                 sizes.count, nil) else { return nil }
        for size in sizes {
            guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
            if let scaled = context.makeImage() { CGImageDestinationAddImage(destination, scaled, nil) }
        }
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}
