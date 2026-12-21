import Foundation
import Testing
@testable import BrowserCore

/// Which level each site gets, how choosing one edits the list, and that it survives a save.
@Suite("Site hardening")
struct SiteHardeningTests {
    let bank = URL(string: "https://www.bank.example/login")!
    let app = URL(string: "https://app.bank.example/")!
    let news = URL(string: "https://news.example/")!

    @Test func sitesCoverSubdomainsAndTheMostSpecificWins() {
        var hardening = SiteHardening(sites: ["bank.example": .lockdown])
        #expect(hardening.level(for: bank) == .lockdown)
        #expect(hardening.level(for: app) == .lockdown)
        #expect(hardening.level(for: news) == .standard)
        hardening.sites["app.bank.example"] = .hardened
        #expect(hardening.level(for: app) == .hardened)
        #expect(hardening.entry(for: app) == "app.bank.example")
        #expect(hardening.level(for: URL(string: "about:blank")) == .standard)
    }

    @Test func choosingTheDefaultRemovesEntriesThatWouldStillDecide() {
        var hardening = SiteHardening(sites: ["bank.example": .lockdown])
        hardening.set(.hardened, for: app)
        #expect(hardening.sites == ["bank.example": .lockdown, "app.bank.example": .hardened])
        hardening.set(.standard, for: app)
        #expect(hardening.level(for: app) == .standard)
        #expect(hardening.sites.isEmpty)
        hardening.set(.lockdown, for: bank)
        #expect(hardening.sites == ["bank.example": .lockdown])
    }

    @Test func aStricterDefaultWithExceptions() {
        var hardening = SiteHardening(sites: ["bank.example": .hardened])
        hardening.setEverySite(.hardened)
        #expect(hardening.sites.isEmpty)
        hardening.set(.standard, for: news)
        #expect(hardening.level(for: news) == .standard)
        #expect(hardening.level(for: bank) == .hardened)
    }

    @Test func levelsOrderAndSurviveASave() throws {
        #expect(HardeningLevel.lockdown.isAtLeast(.hardened))
        #expect(!HardeningLevel.standard.isAtLeast(.hardened))
        var settings = BrowserSettings()
        settings.hardening = SiteHardening(everySite: .hardened, sites: ["news.example": .standard])
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.hardening == settings.hardening)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.hardening == SiteHardening())
    }
}
