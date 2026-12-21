import BrowserCore
import Foundation
import Testing

@Suite("Site icon ranking")
struct SiteIconSourceTests {
    @Test func searchArtworkStaysOnItsOwnOrigin() throws {
        let page = try #require(URL(string: "https://www.google.com/search?q=example"))
        let urls = SiteIconSource.candidates(for: page, shortcut: true)
        #expect(urls.first?.lastPathComponent == "googleg_96dp.png")
        #expect(urls.allSatisfy { $0.host() == page.host() && $0.query == nil })
        let other = try #require(URL(string: "https://docs.google.com/"))
        #expect(!SiteIconSource.candidates(for: other, shortcut: true).contains { $0.path.contains("branding") })
    }

    @Test func prefersVectorsAndLargeSquareIcons() throws {
        let page = try #require(URL(string: "https://example.org:8443/bookmark?item=3"))
        func icon(_ name: String, _ sizes: String = "", _ rel: String = "icon") throws -> SiteIconSource {
            try #require(SiteIconSource(href: "https://example.org:8443/" + name, sizes: sizes, type: "", rel: rel))
        }
        let icons = try [icon("favicon.ico", "16x16"), icon("big.png", "32x32 192X192"),
                         icon("touch.png", "", "apple-touch-icon"), icon("art.svg"), icon("big.png")]
        let ranked = SiteIconSource.candidates(for: page, declared: icons)
        #expect(ranked.map(\.lastPathComponent) == ["art.svg", "big.png", "touch.png", "favicon.ico"])
        let fallbacks = SiteIconSource.candidates(for: page, shortcut: true)
        #expect(fallbacks.allSatisfy { $0.port == 8443 && $0.query == nil && !$0.path.contains("bookmark") })
        #expect(SiteIconSource.candidates(for: URL(fileURLWithPath: "/tmp/test")).isEmpty)
        #expect(SiteIconSource(href: "file:///tmp/test", sizes: "any", type: "", rel: "icon") == nil)
    }
}
