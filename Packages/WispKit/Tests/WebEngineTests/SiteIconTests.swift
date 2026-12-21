import AppKit
import BrowserCore
import Testing
import WebKit
@testable import WebEngine

@Suite("Shortcut icon quality") @MainActor
struct SiteIconTests {
    private func png(_ pixels: Int) throws -> Data {
        let bitmap = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                                   bytesPerRow: 0, bitsPerPixel: 0))
        bitmap.setColor(.systemBlue, atX: 0, y: 0)
        return try #require(bitmap.representation(using: .png, properties: [:]))
    }

    @Test func keepsNativePixelsAndCapsOversizedImages() throws {
        #expect(SiteIconImage.decode(try png(16))?.width == 16)
        #expect(SiteIconImage.decode(try png(512))?.width == 256)
        #expect(SiteIconImage.decode(Data("not an icon".utf8)) == nil)
        let svg = #"<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16"><circle cx="8" cy="8" r="7" fill="red"/></svg>"#
        let image = try #require(SiteIconImage.decode(Data(svg.utf8)))
        #expect(image.width == 256)
        #expect(NSBitmapImageRep(cgImage: image).colorAt(x: 128, y: 128)?.alphaComponent == 1)
    }

    @Test func icoChoosesLargestRepresentationRegardlessOfOrder() throws {
        let small = try png(16), large = try png(128)
        var ico = Data([0, 0, 1, 0, 2, 0])
        func entry(_ size: UInt8, _ length: Int, _ offset: Int) {
            ico.append(contentsOf: [size, size, 0, 0, 1, 0, 32, 0])
            for value in [length, offset] {
                withUnsafeBytes(of: UInt32(value).littleEndian) { ico.append(contentsOf: $0) }
            }
        }
        entry(16, small.count, 38)
        entry(128, large.count, 38 + small.count)
        ico.append(small)
        ico.append(large)
        #expect(SiteIconImage.decode(ico)?.width == 128)
    }

    @Test func cacheUpgradesAndNeverDowngrades() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let loader = FaviconLoader(directory: dir)
        let host = "example.test"
        let small = dir.appendingPathComponent("small.png"), large = dir.appendingPathComponent("large.png")
        try png(16).write(to: small)
        try png(128).write(to: large)
        let original = await loader.load(candidates: [small], host: host)
        #expect(original?.width == 16)
        let upgraded = await loader.load(candidates: [small, large], host: host)
        #expect(upgraded?.width == 128)
        let next = await loader.load(candidates: [small], host: host)
        #expect(next?.width == 128)
        #expect(FaviconLoader(directory: dir).cached(host: host)?.width == 128)
    }

    @Test func discoversIconsInRealPage() async throws {
        let view = WKWebView()
        let page = try #require(URL(string: "https://example.org/posts/one"))
        view.loadHTMLString("""
            <link rel="shortcut icon" sizes="16x16" href="/tiny.png">
            <link rel="apple-touch-icon" href="/large.png">
            <link rel="icon" type="image/svg+xml" href="/sharp">
            <link rel="icon" media="not all" href="/unused.svg">
            <title>Icons</title>
            """, baseURL: page)
        for _ in 0..<100 where view.title != "Icons" { try await Task.sleep(for: .milliseconds(30)) }
        let icons = await PageIcons.candidates(in: view, for: page)
        #expect(icons.map(\.lastPathComponent) == ["sharp", "large.png", "tiny.png", "favicon.ico"])
    }
}
