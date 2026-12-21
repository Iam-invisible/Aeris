import Foundation
import Testing
@testable import BrowserCore

@Suite("Side apps")
struct SideAppTests {
    private func url(_ string: String) -> URL { URL(string: string)! }

    @Test func addingSkipsTheSameHost() {
        var apps: [SideApp] = []
        let first = SideApps.add(SideApp(url: url("https://web.whatsapp.com/"), name: "WhatsApp"), to: &apps)
        #expect(apps.count == 1)
        let again = SideApps.add(SideApp(url: url("https://WEB.whatsapp.com/some/chat"), name: "Other"), to: &apps)
        #expect(apps.count == 1)
        #expect(again?.id == first?.id)
        // "www." doesn't make a different app; another subdomain does.
        SideApps.add(SideApp(url: url("https://www.messenger.com/"), name: "Messenger"), to: &apps)
        #expect(SideApps.app(for: url("https://messenger.com/t/1"), in: apps)?.name == "Messenger")
        SideApps.add(SideApp(url: url("https://calendar.google.com/"), name: "Calendar"), to: &apps)
        SideApps.add(SideApp(url: url("https://mail.google.com/"), name: "Gmail"), to: &apps)
        #expect(apps.map(\.name) == ["WhatsApp", "Messenger", "Calendar", "Gmail"])
    }

    @Test func onlyWebAddressesCanBeDocked() {
        var apps: [SideApp] = []
        #expect(SideApps.add(SideApp(url: url("file:///tmp/a.html"), name: "File"), to: &apps) == nil)
        #expect(SideApps.add(SideApp(url: url("wisp://settings"), name: "Settings"), to: &apps) == nil)
        #expect(apps.isEmpty)
    }

    @Test func suggestionsHideDockedApps() {
        var apps: [SideApp] = []
        let all = SideApps.remainingSuggestions(apps)
        #expect(all.count == SideApps.suggestions.count)
        #expect(Set(all.map(\.name)).count == all.count)
        SideApps.add(SideApps.suggestions[0].app, to: &apps)
        #expect(!SideApps.remainingSuggestions(apps).contains { $0.name == SideApps.suggestions[0].name })
        #expect(SideApps.suggestions.contains { $0.usesPhoneLayout })
    }

    @Test func moving() {
        var apps = ["A", "B", "C"].map { SideApp(url: url("https://\($0.lowercased()).example"), name: $0) }
        SideApps.move(apps[2].id, before: apps[0].id, in: &apps)
        #expect(apps.map(\.name) == ["C", "A", "B"])
        SideApps.move(apps[0].id, before: nil, in: &apps)
        #expect(apps.map(\.name) == ["A", "B", "C"])
        SideApps.move(apps[1].id, before: apps[1].id, in: &apps)
        #expect(apps.map(\.name) == ["A", "B", "C"])
    }

    @Test func panelWidthIsClamped() {
        #expect(SideApps.clampedPanelWidth(100) == SideApps.panelWidthRange.lowerBound)
        #expect(SideApps.clampedPanelWidth(5000) == SideApps.panelWidthRange.upperBound)
        #expect(SideApps.clampedPanelWidth(450) == 450)
        #expect(SideApps.clampedPanelWidth(.nan) == SideApps.defaultPanelWidth)
    }

    @Test func unloadsPastTheBudget() {
        let ids = (0..<5).map { _ in UUID() }
        // Most recent first; nothing on screen: the first three stay.
        #expect(SideApps.appsToUnload(recent: ids, showing: nil, keep: 3) == Array(ids[3...]))
        // The one on screen always stays and counts toward the budget.
        #expect(SideApps.appsToUnload(recent: ids, showing: ids[4], keep: 3) == [ids[2], ids[3]])
        #expect(SideApps.appsToUnload(recent: ids, showing: ids[0], keep: 0) == Array(ids[1...]))
        #expect(SideApps.appsToUnload(recent: ids, showing: nil, keep: 0) == ids)
    }

    @Test func settingsDecodeOlderAndBrokenData() throws {
        // Settings saved before side apps existed get the defaults.
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.sideApps == SideAppSettings())
        #expect(old.isEnabled(.sideApps))
        // One unreadable app is dropped, not the list; a width out of range is clamped.
        let json = """
        {"apps": [{"id": "E621E1F8-C36C-495A-93FC-0C247A3E6E5F", "url": "https://discord.com/app", "name": "Discord"},
                  {"name": "Broken"}],
         "panelWidth": 9000, "showsBar": false}
        """
        let decoded = try JSONDecoder().decode(SideAppSettings.self, from: Data(json.utf8))
        #expect(decoded.apps.map(\.name) == ["Discord"])
        #expect(decoded.apps.first?.usesPhoneLayout == false)
        #expect(decoded.panelWidth == SideApps.panelWidthRange.upperBound)
        #expect(decoded.showsBar == false)
        #expect(decoded.keepLoaded == SideApps.defaultKeepLoaded)
        let roundTrip = try JSONDecoder().decode(SideAppSettings.self, from: JSONEncoder().encode(decoded))
        #expect(roundTrip == decoded)
    }

    @Test func spotifyIsBuiltIn() {
        var apps: [SideApp] = []
        #expect(SideApps.spotify(in: apps) == SideApps.spotify)
        // Docking Spotify (from the suggestions or by hand) keeps the built-in one's id.
        let docked = SideApps.add(SideApp(url: url("https://open.spotify.com/playlist/1"), name: "Music"), to: &apps)
        #expect(docked?.id == SideApps.spotify.id)
        #expect(SideApps.spotify(in: apps).name == "Music")
        #expect(SideApps.keepsPlaying(SideApps.spotify))
        #expect(!SideApps.keepsPlaying(SideApp(url: url("https://web.whatsapp.com/"), name: "WhatsApp")))
    }

    @Test func spotifyGetsItsOwnWidthAndFits() {
        let chat = SideApp(url: url("https://web.whatsapp.com/"), name: "WhatsApp")
        var settings = SideAppSettings()
        #expect(settings.panelWidth(for: SideApps.spotify) == SideApps.defaultSpotifyWidth)
        #expect(settings.panelWidth(for: chat) == SideApps.defaultPanelWidth)
        // Dragging Spotify's edge doesn't move the other apps' width, and each keeps to its own range.
        settings.setPanelWidth(100, for: SideApps.spotify)
        #expect(settings.spotifyPanelWidth == SideApps.spotifyWidthRange.lowerBound)
        #expect(settings.panelWidth == SideApps.defaultPanelWidth)
        settings.setPanelWidth(900, for: chat)
        #expect(settings.panelWidth == SideApps.panelWidthRange.upperBound)
        #expect(SideApps.defaultWidth(for: SideApps.spotify) == SideApps.defaultSpotifyWidth)

        // Spotify's 800 px layout is zoomed to fit, but never below the smallest readable zoom.
        #expect(SideApps.pageZoom(for: SideApps.spotify, panelWidth: 640) == 0.8)
        #expect(SideApps.pageZoom(for: SideApps.spotify, panelWidth: 1000) == 1)
        #expect(SideApps.pageZoom(for: SideApps.spotify, panelWidth: 300) == SideApps.spotifyMinimumZoom)
        // The narrowest Spotify panel still fits its layout at that zoom.
        #expect(SideApps.spotifyWidthRange.lowerBound / SideApps.spotifyMinimumZoom >= SideApps.spotifyLayoutWidth)
        // Other apps, and Spotify's phone layout, are never zoomed.
        #expect(SideApps.pageZoom(for: chat, panelWidth: 320) == 1)
        var phone = SideApps.spotify
        phone.usesPhoneLayout = true
        #expect(SideApps.pageZoom(for: phone, panelWidth: 560) == 1)
    }
}
