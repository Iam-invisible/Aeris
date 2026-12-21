import Foundation
import Testing
@testable import BrowserCore

@Suite("Site permissions")
struct SitePermissionsTests {
    private func request(_ permissions: Set<SitePermission>, _ site: String? = "meet.example.com",
                         embeddedIn: String? = nil, isPrivate: Bool = false) -> SitePermissionRequest {
        SitePermissionRequest(permissions: permissions, site: site, host: site ?? "plain.example", embeddedIn: embeddedIn,
                              isPrivate: isPrivate)
    }

    @Test func asksUntilAnswered() {
        var saved = SitePermissions()
        #expect(saved.decide(request([.camera])) == .ask)
        saved.set(.always, for: .camera, on: "meet.example.com")
        #expect(saved.decide(request([.camera])) == .allow)
        #expect(saved.decide(request([.location])) == .ask)
        saved.set(.never, for: .camera, on: "meet.example.com")
        #expect(saved.decide(request([.camera])) == .deny)
        saved.set(.ask, for: .camera, on: "meet.example.com")
        #expect(saved.isEmpty && saved.decide(request([.camera])) == .ask)
    }

    @Test func cameraAndMicrophoneTogether() {
        var saved = SitePermissions()
        saved.set(.always, for: .camera, on: "meet.example.com")
        #expect(saved.decide(request([.camera, .microphone])) == .ask)
        saved.set(.never, for: .microphone, on: "meet.example.com")
        #expect(saved.decide(request([.camera, .microphone])) == .deny)
        saved.set(.always, for: .microphone, on: "meet.example.com")
        #expect(saved.decide(request([.camera, .microphone])) == .allow)
    }

    @Test func answersStayWithTheExactSite() {
        var saved = SitePermissions()
        saved.set(.always, for: .camera, on: "example.com")
        #expect(saved.decide(request([.camera], "other.example.com")) == .ask)
        #expect(saved.decide(request([.camera], "https://example.com:8443")) == .ask)
        #expect(saved.decide(request([.camera], nil)) == .ask)
    }

    @Test func framesInsideAnotherSiteNeverGetAlways() {
        var saved = SitePermissions()
        saved.set(.always, for: .location, on: "maps.example")
        saved.set(.always, for: .location, on: "shop.example")
        let embedded = request([.location], "maps.example", embeddedIn: "shop.example")
        #expect(saved.decide(embedded) == .ask && !embedded.canRemember)
        saved.set(.never, for: .location, on: "shop.example")
        #expect(saved.decide(embedded) == .deny)
    }

    @Test func privateWindowsKeepNeverOnly() {
        var saved = SitePermissions()
        saved.set(.always, for: .camera, on: "meet.example.com")
        #expect(saved.decide(request([.camera], isPrivate: true)) == .ask)
        #expect(!request([.camera], isPrivate: true).canRemember)
        saved.set(.never, for: .camera, on: "meet.example.com")
        #expect(saved.decide(request([.camera], isPrivate: true)) == .deny)
    }

    @Test func siteNames() {
        #expect(SitePermissions.site(for: URL(string: "https://Meet.Example.com/room?x=1")) == "meet.example.com")
        #expect(SitePermissions.site(for: URL(string: "https://example.com:443/")) == "example.com")
        #expect(SitePermissions.site(for: URL(string: "https://example.com:8443/")) == "https://example.com:8443")
        #expect(SitePermissions.site(for: URL(string: "http://localhost:3000/")) == "http://localhost:3000")
        #expect(SitePermissions.site(for: URL(string: "http://example.com/")) == nil)
        #expect(SitePermissions.site(for: URL(string: "http://localhost.example.com/")) == nil)
        #expect(SitePermissions.site(for: URL(string: "about:blank")) == nil)
        // WebKit's origins say port 0 for the scheme's own port.
        #expect(SitePermissions.site(scheme: "https", host: "example.com", port: 0) == "example.com")
    }

    @Test func savedWithTheSettings() throws {
        var settings = BrowserSettings()
        settings.sitePermissions.set(.always, for: .camera, on: "b.example")
        settings.sitePermissions.set(.never, for: .location, on: "a.example")
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.sitePermissions == settings.sitePermissions)
        #expect(decoded.sitePermissions.entries.map(\.id) == ["a.example location", "b.example camera"])
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8)).sitePermissions.isEmpty)
    }

    @Test func unknownAnswersDontLoseTheRest() throws {
        let json = #"{"a.example":{"camera":"never","telepathy":"always","location":"sometimes"}}"#
        let saved = try JSONDecoder().decode(SitePermissions.self, from: Data(json.utf8))
        #expect(saved.entries.map(\.id) == ["a.example camera"])
    }

    @Test func wording() {
        #expect(SitePermission.phrase([.microphone, .camera]) == "camera and microphone")
        #expect(SitePermission.phrase([.location]) == "location")
    }
}
