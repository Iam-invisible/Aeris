import BrowserCore
import Foundation
import Testing

struct PrivacyPolicyTests {
    @Test func grantsAreShortLivedAndBoundToTabAndSite() {
        let tab = UUID(), now = Date.now
        var session = PrivacySession(), saved = SitePermissions()
        func request(_ permissions: Set<SitePermission>, site: String? = "call.test",
                     embedded: String? = nil, privateWindow: Bool = false) -> SitePermissionRequest {
            .init(permissions: permissions, site: site, host: "call.test", embeddedIn: embedded, isPrivate: privateWindow)
        }
        let camera = request([.camera])
        for other in [request([.camera], embedded: "other.test"), request([.camera], privateWindow: true),
                      request([.camera], site: nil)] {
            session.allow(other, tab: tab, until: now + 90, saved: saved)
        }
        #expect(session.grants.isEmpty)
        session.allow(camera, tab: tab, until: now + 60, saved: saved)
        #expect(session.covers(camera, tab: tab, saved: saved, now: now + 59))
        #expect(!session.covers(camera, tab: tab, saved: saved, now: now + 60))
        #expect(!session.covers(camera, tab: UUID(), saved: saved))
        #expect(!session.covers(request([.camera], site: "https://call.test:444"), tab: tab, saved: saved))
        #expect(!session.covers(request([.camera], privateWindow: true), tab: tab, saved: saved))
        #expect(!session.covers(request([.camera], embedded: "other.test"), tab: tab, saved: saved))
        let both = request([.camera, .microphone])
        #expect(!session.covers(both, tab: tab, saved: saved))
        saved.set(.always, for: .microphone, on: "call.test")
        #expect(session.covers(both, tab: tab, saved: saved))
        saved.set(.never, for: .camera, on: "call.test")
        #expect(!session.covers(both, tab: tab, saved: saved))
        session.remove { $0.tab == tab }
        #expect(session.grants.isEmpty)
    }

    @Test func receiptsStayBoundedAndCanBeClearedSeparately() {
        var window = PrivacySession()
        for i in 0..<250 { window.record("example.test", "Location", "\(i)") }
        window.record("example.test", "Helper", "Reload requested", extensionEvent: true)
        window.record("example.test", "Helper", "Reload requested", extensionEvent: true)
        #expect(window.receipts.count == 200)
        #expect(window.receipts.first?.result == "51")
        window.clear(extensions: false)
        #expect(window.receipts.count == 1)
        window.clear(extensions: true)
        #expect(window.receipts.isEmpty)
    }

    @Test func strictRoundTripPreservesEverydayChoices() throws {
        var settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        settings.globalPrivacyControl = false
        settings.shieldsLevel = .off
        settings.searchSuggestionsEnabled = true
        settings.privacy.protectedSites = ["example.test"]
        let original = settings
        settings.setStrictPrivacy(true)
        settings.setStrictPrivacy(true)
        #expect(settings.shieldsLevel == .strict && settings.globalPrivacyControl && settings.httpsOnly)
        #expect(settings.prefetch == .off && !settings.searchSuggestionsEnabled)
        var restored = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.privacy.strict)
        restored.setStrictPrivacy(false)
        #expect(restored == original)
    }

    @Test func protectionUsesHostBoundariesAndFiltersEverySpace() {
        var prefs = PrivacyPreferences()
        #expect(PrivacyPreferences.site(" HTTPS://EXAMPLE.test.:8443/inbox?q=1 ") == "example.test")
        for bad in ["", "not a domain", "*.test", "file:///a", "https://caller@example.test", "a..test"] {
            #expect(PrivacyPreferences.site(bad) == nil)
        }
        prefs.protectedSites = ["example.test"]
        #expect(prefs.protects(URL(string: "https://a.example.test./")))
        #expect(!prefs.protects(URL(string: "https://unrelatedexample.test/example.test")))
        #expect(!prefs.protects(URL(string: "https://example.test.unrelated.test/")))
        func tab(_ host: String) -> TabSnapshot {
            .init(id: UUID(), url: URL(string: "https://" + host), title: host, isPinned: false, interactionState: Data([1]))
        }
        let tabs = [tab("private.example.test"), tab("docs.test")]
        let snapshot = WindowSnapshot(id: UUID(), tabs: tabs, selectedTabID: nil, recentOrder: [], frame: nil,
                                      isSidebarVisible: nil, spaces: [.init(spaceID: UUID(), tabs: tabs,
                                                                           selectedTabID: nil, recentOrder: [])])
        #expect(PrivacyPreferences().forRewind(snapshot) == snapshot)
        let clean = prefs.forRewind(snapshot)
        #expect(clean.tabs.map(\.title) == ["docs.test"])
        #expect(clean.tabs == clean.spaces?.first?.tabs)
        #expect(clean.tabs.first?.interactionState == nil)
        #expect(snapshot.tabs[1].interactionState != nil)
    }
}
