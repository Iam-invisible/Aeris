import Foundation
import Testing
@testable import BrowserCore

@Suite("Feature settings")
struct FeatureSettingsTests {
    @Test func featuresStartOnAndUnknownNamesAreSkipped() throws {
        #expect(BrowserFeature.allCases.filter { !$0.isOptIn }.allSatisfy(BrowserSettings().isEnabled))
        #expect(!BrowserSettings().isEnabled(.assistant))
        let json = #"{"disabledFeatures": ["reader", "somethingFromTheFuture"], "darkPages": "always"}"#
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: Data(json.utf8))
        #expect(decoded.disabledFeatures == [.reader])
        #expect(!decoded.isEnabled(.reader))
        #expect(decoded.isEnabled(.darkMode))
        #expect(decoded.darkPages == .always)
        // Settings saved before these existed keep their defaults.
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.darkPages == .off)
        #expect(old.readerStyle == ReaderStyle())
    }

    @Test func darkPagesPolicy() {
        #expect(!DarkPagesPolicy.isDark(host: "a.com", mode: .off, offSites: [], systemIsDark: true))
        #expect(DarkPagesPolicy.isDark(host: "a.com", mode: .always, offSites: [], systemIsDark: false))
        #expect(!DarkPagesPolicy.isDark(host: "a.com", mode: .withSystem, offSites: [], systemIsDark: false))
        #expect(DarkPagesPolicy.isDark(host: "a.com", mode: .withSystem, offSites: [], systemIsDark: true))
        #expect(!DarkPagesPolicy.isDark(host: "news.a.com", mode: .always, offSites: ["a.com"], systemIsDark: true))
        #expect(DarkPagesPolicy.isDark(host: "nota.com", mode: .always, offSites: ["a.com"], systemIsDark: true))
        #expect(DarkPagesPolicy.site(for: "WWW.Example.com") == "example.com")
    }

    @Test func readerTextSizeStaysInRange() {
        var style = ReaderStyle()
        style.textSize = ReaderStyle.textSizes.last!
        #expect(style.resized(by: 1).textSize == ReaderStyle.textSizes.last)
        style.textSize = ReaderStyle.textSizes.first!
        #expect(style.resized(by: -1).textSize == ReaderStyle.textSizes.first)
        #expect(ReaderStyle().resized(by: 1).textSize == 22)
    }
}
