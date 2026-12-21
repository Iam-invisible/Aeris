import Foundation
import Testing
@testable import BrowserCore

@Suite("Boosts")
struct BoostTests {
    private func url(_ string: String) -> URL { URL(string: string)! }
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func emptyAndDisabledBoostsProduceNoCSS() {
        let empty = Boost(site: "example.com", modified: date)
        #expect(empty.isEmpty)
        #expect(BoostCSS.stylesheet(for: empty) == "")
        let blankStuff = Boost(site: "example.com", hiddenSelectors: ["  "], textColor: "nope", customCSS: " \n ")
        #expect(blankStuff.isEmpty)
        var disabled = Boost(site: "example.com", hiddenSelectors: [".ad"], modified: date)
        #expect(!disabled.isEmpty)
        disabled.isEnabled = false
        #expect(BoostCSS.stylesheet(for: disabled) == "")
    }

    @Test func hiddenSelectorsGetOneRuleEachAndUnsafeOnesAreSkipped() {
        let boost = Boost(site: "example.com", hiddenSelectors: [".ad", "#cookie-banner > div", "a { color: red }",
                                                                 "x;y", "", "<script>", "@import"])
        let css = BoostCSS.stylesheet(for: boost)
        #expect(css == ".ad { display: none !important; }\n#cookie-banner > div { display: none !important; }\n")
    }

    @Test func safeSelectors() {
        #expect(BoostCSS.isSafeSelector(".header"))
        #expect(BoostCSS.isSafeSelector(#"div[data-testid="promo"]"#))
        #expect(BoostCSS.isSafeSelector("main > article:nth-child(2)"))
        #expect(!BoostCSS.isSafeSelector(""))
        #expect(!BoostCSS.isSafeSelector("   "))
        #expect(!BoostCSS.isSafeSelector("a{"))
        #expect(!BoostCSS.isSafeSelector("a}"))
        #expect(!BoostCSS.isSafeSelector("a;b"))
        #expect(!BoostCSS.isSafeSelector("a<b"))
        #expect(!BoostCSS.isSafeSelector("@media"))
        #expect(!BoostCSS.isSafeSelector("a\nb"))
        #expect(BoostCSS.isSafeSelector(String(repeating: "a", count: 500)))
        #expect(!BoostCSS.isSafeSelector(String(repeating: "a", count: 501)))
    }

    @Test func styleRulesAndCustomCSSOrder() {
        let boost = Boost(site: "example.com", font: .serif, pageWidth: .medium, textColor: "#ABC",
                          backgroundColor: "fafafa", customCSS: "  h1 { color: teal; }  ")
        let css = BoostCSS.stylesheet(for: boost)
        let lines = css.split(separator: "\n").map(String.init)
        #expect(lines.count == 4)
        #expect(lines[0].hasPrefix("html, body, body *:not(code):not(pre):not(kbd):not(samp):not([class*=\"icon\"])"))
        #expect(lines[0].contains("font-family: ui-serif"))
        #expect(lines[0].hasSuffix("!important; }"))
        #expect(lines[1] == "body { max-width: 860px !important; margin-left: auto !important; margin-right: auto !important; }")
        #expect(lines[2] == "html, body { background-color: #fafafa !important; color: #aabbcc !important; }")
        #expect(lines[3] == "h1 { color: teal; }")
        #expect(css.hasSuffix("\n"))
    }

    @Test func widthsAndFonts() {
        #expect(BoostWidth.original.maxWidth == nil)
        #expect(BoostWidth.narrow.maxWidth == 640)
        #expect(BoostWidth.wide.maxWidth == 1100)
        #expect(BoostFont.original.cssFontFamily == nil)
        #expect(BoostFont.allCases.dropFirst().allSatisfy { $0.cssFontFamily != nil })
        #expect(BoostFont.monospaced.displayName == "Monospaced")
        #expect(BoostWidth.medium.displayName == "Medium")
    }

    @Test func colorNormalization() {
        #expect(BoostCSS.normalizedColor("#fff") == "#ffffff")
        #expect(BoostCSS.normalizedColor("ABC") == "#aabbcc")
        #expect(BoostCSS.normalizedColor("#1A2b3C") == "#1a2b3c")
        #expect(BoostCSS.normalizedColor(" 123456 ") == "#123456")
        #expect(BoostCSS.normalizedColor("#ggg") == nil)
        #expect(BoostCSS.normalizedColor("#1234") == nil)
        #expect(BoostCSS.normalizedColor("red") == nil)
        #expect(BoostCSS.normalizedColor("") == nil)
        #expect(BoostCSS.normalizedColor("##fff") == nil)
    }

    @Test func mostSpecificEnabledBoostWins() {
        let parent = Boost(site: "example.com", hiddenSelectors: [".a"])
        let child = Boost(site: "news.example.com", hiddenSelectors: [".b"])
        let off = Boost(site: "deep.news.example.com", isEnabled: false, hiddenSelectors: [".c"])
        let boosts = [parent, child, off]
        #expect(BoostMatching.boost(forHost: "example.com", in: boosts)?.id == parent.id)
        #expect(BoostMatching.boost(forHost: "www.example.com", in: boosts)?.id == parent.id)
        #expect(BoostMatching.boost(forHost: "shop.example.com", in: boosts)?.id == parent.id)
        #expect(BoostMatching.boost(forHost: "news.example.com", in: boosts)?.id == child.id)
        #expect(BoostMatching.boost(forHost: "deep.news.example.com", in: boosts)?.id == child.id)
        #expect(BoostMatching.boost(forHost: "NEWS.Example.com", in: boosts)?.id == child.id)
        #expect(BoostMatching.boost(forHost: "notexample.com", in: boosts) == nil)
        #expect(BoostMatching.boost(forHost: "example.org", in: boosts) == nil)
        #expect(BoostMatching.boost(forHost: "", in: boosts) == nil)
    }

    @Test func siteKeys() {
        #expect(BoostMatching.siteKey(for: url("https://www.Example.com/path")) == "example.com")
        #expect(BoostMatching.siteKey(for: url("http://news.example.com")) == "news.example.com")
        #expect(BoostMatching.siteKey(for: url("file:///tmp/a.html")) == nil)
        #expect(BoostMatching.siteKey(for: url("about:blank")) == nil)
    }

    @Test func fileRoundTripsAndMissingFileIsEmpty() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-boosts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appendingPathComponent("nested/boosts.json")
        #expect(try BoostsFile.load(from: fileURL) == BoostsFile())

        let file = BoostsFile(boosts: [
            Boost(site: "example.com", hiddenSelectors: [".ad"], font: .rounded, pageWidth: .narrow,
                  textColor: "#111111", backgroundColor: "#eeeeee", customCSS: "p { line-height: 1.6 }",
                  modified: Date(timeIntervalSince1970: 1_700_000_000.25)),
        ])
        try file.save(to: fileURL)
        #expect(try BoostsFile.load(from: fileURL) == file)
        let text = try String(contentsOf: fileURL, encoding: .utf8)
        #expect(text.contains("1700000000.25"))
    }

    @Test func decodingToleratesMissingAndUnknownValues() throws {
        let json = #"{"boosts":[{"site":"example.com","font":"comic-sans","hiddenSelectors":[".x"]}]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let file = try decoder.decode(BoostsFile.self, from: Data(json.utf8))
        let boost = try #require(file.boosts.first)
        #expect(boost.site == "example.com")
        #expect(boost.isEnabled)
        #expect(boost.font == .original)
        #expect(boost.pageWidth == .original)
        #expect(boost.hiddenSelectors == [".x"])
        #expect(boost.customCSS == "")
        #expect(try decoder.decode(BoostsFile.self, from: Data("{}".utf8)).boosts.isEmpty)
    }
}
