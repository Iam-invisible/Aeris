import Foundation
import Testing
@testable import BrowserCore

@Suite struct VPNTests {
    private let proton = VPNProvider.proton

    @Test func systemStatusNumbersMapToStatus() {
        #expect(VPNStatus(systemStatus: -1) == .off)
        #expect(VPNStatus(systemStatus: 0) == .off)
        #expect(VPNStatus(systemStatus: 1) == .connecting)
        #expect(VPNStatus(systemStatus: 2) == .on)
        #expect(VPNStatus(systemStatus: 3) == .disconnecting)
        #expect(VPNStatus(systemStatus: 42) == .off)
    }

    @Test func findsProtonsProfileByBundleID() {
        let services = [
            VPNService(id: "A", name: "Hotspot Shield VPN", providerID: "com.anchorfree.hss-mac", isEnabled: false),
            VPNService(id: "B", name: "Work", providerID: "com.cisco.anyconnect"),
            VPNService(id: "C", name: "ProtonVPN", providerID: "ch.protonvpn.mac"),
        ]
        #expect(VPNService.profile(for: proton, in: services)?.id == "C")
        #expect(VPNService.profile(for: proton, in: Array(services.prefix(2))) == nil)
    }

    @Test func prefersAnEnabledProfileAndMatchesByNameWithoutBundleID() {
        let services = [
            VPNService(id: "old", name: "ProtonVPN", providerID: "ch.protonvpn.mac", isEnabled: false),
            VPNService(id: "ikev2", name: "Proton VPN IKEv2", providerID: nil),
            VPNService(id: "other", name: "Proton Mail", providerID: nil),
        ]
        #expect(VPNService.profile(for: proton, in: services)?.id == "ikev2")
        #expect(VPNService.profile(for: proton, in: [services[0]])?.id == "old")
        // Another app whose ID only starts with the same letters isn't Proton's.
        let lookalike = VPNService(id: "x", name: "Other", providerID: "ch.protonvpn.macfake")
        #expect(VPNService.profile(for: proton, in: [lookalike]) == nil)
    }

    @Test func stateSaysWhatToDo() {
        #expect(VPNState.make(appInstalled: false, hasProfile: false, status: .off) == .notInstalled)
        #expect(VPNState.make(appInstalled: true, hasProfile: false, status: .on) == .needsSetup)
        #expect(VPNState.make(appInstalled: false, hasProfile: true, status: .on) == .status(.on))

        #expect(VPNState.notInstalled.setupTitle(for: proton) == "Install")
        #expect(VPNState.needsSetup.setupTitle(for: proton) == "Sign in")
        #expect(VPNState.status(.off).setupTitle(for: proton) == nil)
        #expect(!VPNState.needsSetup.canSwitch)
        #expect(VPNState.status(.off).canSwitch)

        #expect(VPNState.status(.connecting).isOnOrStarting)
        #expect(!VPNState.status(.disconnecting).isOnOrStarting)
        #expect(VPNState.status(.on).indicator == .on)
        #expect(VPNState.status(.off).indicator == .off)
        #expect(VPNState.status(.connecting).indicator == .changing)
        #expect(VPNState.status(.disconnecting).indicator == .changing)
        #expect(VPNState.needsSetup.indicator == .unavailable)
        #expect(VPNState.status(.off).help(for: proton) == "Proton VPN is off")
        #expect(VPNState.status(.on).detail(for: proton) == "On · covers your whole Mac")
    }

    @Test func noticesAProfileThatReconnectsByItself() {
        let start = Date(timeIntervalSince1970: 1_000)
        var watch = VPNStopWatch()
        let came1 = watch.cameBack(.on, at: start)
        #expect(!came1)

        watch.didAskToStop(at: start)
        let came2 = watch.cameBack(.disconnecting, at: start.addingTimeInterval(0.2))
        #expect(!came2)
        let came3 = watch.cameBack(.off, at: start.addingTimeInterval(0.5))
        #expect(!came3)
        let came4 = watch.cameBack(.connecting, at: start.addingTimeInterval(1))
        #expect(came4)
        // Only once.
        let came5 = watch.cameBack(.on, at: start.addingTimeInterval(2))
        #expect(!came5)

        watch.didAskToStop(at: start)
        let came6 = watch.cameBack(.connecting, at: start.addingTimeInterval(VPNStopWatch.window + 1))
        #expect(!came6)
        #expect(watch.stoppedAt == nil)
    }

    @Test func theSwitchStartsAndStopsAndShowsTheTapAtOnce() {
        var vpn = VPNSwitch()
        #expect(vpn.ask(on: true, status: .off) == .start)
        // Before macOS's first report, it already reads as connecting.
        #expect(vpn.shown(.off) == .connecting)
        #expect(vpn.statusChanged(to: .connecting) == nil)
        #expect(!vpn.isWaiting)
        #expect(vpn.shown(.connecting) == .connecting)
        #expect(vpn.ask(on: true, status: .on) == nil)

        #expect(vpn.ask(on: false, status: .on) == .stop)
        #expect(vpn.shown(.on) == .disconnecting)
        #expect(vpn.statusChanged(to: .disconnecting) == nil)
        #expect(vpn.shown(.off) == .off)
        #expect(vpn.ask(on: false, status: .off) == nil)

        // Turning off while it's still connecting stops it.
        #expect(vpn.ask(on: false, status: .connecting) == .stop)
    }

    /// A tap on while it's still turning off isn't lost: the start goes out the moment it's off.
    @Test func aStartWhileTurningOffWaitsForOff() {
        var vpn = VPNSwitch()
        #expect(vpn.ask(on: true, status: .disconnecting) == nil)
        #expect(vpn.isWaiting)
        #expect(vpn.shown(.disconnecting) == .connecting)
        #expect(vpn.statusChanged(to: .disconnecting) == nil)
        #expect(vpn.statusChanged(to: .off) == .start)
        #expect(vpn.shown(.off) == .connecting)
        #expect(vpn.statusChanged(to: .connecting) == nil)
        #expect(!vpn.isWaiting)

        // Changing your mind before it's off drops the waiting start.
        var undecided = VPNSwitch()
        #expect(undecided.ask(on: true, status: .disconnecting) == nil)
        #expect(undecided.ask(on: false, status: .disconnecting) == nil)
        #expect(undecided.statusChanged(to: .off) == nil)
        #expect(undecided.shown(.off) == .off)
    }

    @Test func aRefusedCommandStopsWaiting() {
        var vpn = VPNSwitch()
        #expect(vpn.ask(on: true, status: .off) == .start)
        vpn.failed()
        #expect(vpn.shown(.off) == .off)
        // A start that never got going ends when macOS says it's off.
        #expect(vpn.ask(on: true, status: .off) == .start)
        #expect(vpn.statusChanged(to: .off) == nil)
        #expect(vpn.shown(.off) == .off)
    }

    @Test func settingsDecodeWithDefaults() throws {
        let empty = try JSONDecoder().decode(VPNSettings.self, from: Data("{}".utf8))
        #expect(empty == VPNSettings())
        #expect(!empty.connectsOnLaunch && !empty.connectsForPrivateWindows && empty.showsConnectionCard)

        let partial = try JSONDecoder().decode(VPNSettings.self, from: Data(#"{"connectsOnLaunch":true}"#.utf8))
        #expect(partial.connectsOnLaunch && partial.showsConnectionCard)

        var settings = BrowserSettings()
        settings.vpn.connectsForPrivateWindows = true
        let decoded = try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.vpn.connectsForPrivateWindows)
    }

    @Test func vpnIsAPrivacyToolBehindItsSwitch() {
        #expect(WispTool.vpn.category == .privacy)
        #expect(WispTool.vpn.requiredFeature == .vpn)
        #expect(!WispTool.vpn.needsPage)
        #expect(ToolSearch.matches("vpn").first == .vpn)
        #expect(BrowserSettings().isEnabled(.vpn))
    }

    // MARK: Where you connected

    @Test func readsWhereTheVPNPutsYou() throws {
        let json = #"{"ip":"203.0.113.7","city":"Zurich","region":"Zurich","country":"ch","org":"AS9009 M247 Europe SRL","loc":"47.37,8.54"}"#
        let location = try #require(VPNLocation.parseIPInfo(Data(json.utf8)))
        #expect(location.ip == "203.0.113.7")
        #expect(location.countryCode == "CH")
        #expect(location.network == "M247 Europe SRL")
        #expect(location.city == "Zurich")
        #expect(location.flag == "🇨🇭")
        let english = Locale(identifier: "en_US")
        #expect(location.placeName(locale: english) == "Zurich, Switzerland")
        var noCity = location
        noCity.city = nil
        #expect(noCity.placeName(locale: english) == "Switzerland")

        #expect(VPNLocation.parseIPInfo(Data(#"{"error":{"title":"Rate limit exceeded"}}"#.utf8)) == nil)
        #expect(VPNLocation.parseIPInfo(Data("not json".utf8)) == nil)
    }

    @Test func readsCloudflaresTrace() throws {
        let trace = "fl=1f1\nh=www.cloudflare.com\nip=198.51.100.4\nts=1.2\ncolo=EWR\nloc=US\ntls=TLSv1.3\n"
        let location = try #require(VPNLocation.parseCloudflareTrace(Data(trace.utf8)))
        #expect(location.ip == "198.51.100.4")
        #expect(location.countryCode == "US")
        #expect(location.city == nil)
        #expect(VPNLocation.parseCloudflareTrace(Data("ip=1.2.3.4\nloc=XX\n".utf8)) == nil)
        #expect(VPNLocation.parseCloudflareTrace(Data("nothing".utf8)) == nil)
    }

    // MARK: Installing Proton VPN

    private static let feed = """
    <?xml version="1.0" encoding="utf-8"?>
    <rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
      <channel>
        <title>ProtonVPN Changelog</title>
        <item>
          <title>Version 6.6.0-beta.1</title>
          <sparkle:channel>beta</sparkle:channel>
          <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
          <enclosure url="https://vpn.protondownload.com/download/macos/6.6.0-beta.1/ProtonVPN_mac_v6.6.0.dmg"
                     sparkle:shortVersionString="6.6.0" sparkle:edSignature="beta" length="10" type="application/octet-stream"/>
        </item>
        <item>
          <title>Version 6.5.2</title>
          <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
          <enclosure url="https://vpn.protondownload.com/download/macos/6.5.2/ProtonVPN_mac_v6.5.2.dmg"
                     sparkle:version="3624198.2610060731" sparkle:shortVersionString="6.5.2"
                     sparkle:edSignature="c2ln" length="124928371" hash="ABCDEF" type="application/octet-stream"/>
        </item>
        <item>
          <title>Version 7.0.0</title>
          <sparkle:minimumSystemVersion>99.0</sparkle:minimumSystemVersion>
          <enclosure url="https://vpn.protondownload.com/download/macos/7.0.0/ProtonVPN_mac_v7.0.0.dmg"
                     sparkle:shortVersionString="7.0.0" length="1"/>
        </item>
        <item>
          <title>Version 6.5.1</title>
          <enclosure url="http://example.com/insecure.dmg" sparkle:shortVersionString="6.5.1"/>
        </item>
        <item>
          <title>Version 6.4.0</title>
          <enclosure url="https://vpn.protondownload.com/download/macos/6.4.0/ProtonVPN_mac_v6.4.0.dmg"
                     sparkle:shortVersionString="6.4.0" length="5"/>
        </item>
      </channel>
    </rss>
    """

    @Test func readsTheUpdateFeed() throws {
        let releases = SparkleFeed.releases(in: Data(Self.feed.utf8))
        // The plain-http one is dropped.
        #expect(releases.map(\.version) == ["6.6.0", "6.5.2", "7.0.0", "6.4.0"])
        let stable = try #require(releases.first { $0.version == "6.5.2" })
        #expect(stable.channel == nil)
        #expect(stable.length == 124_928_371)
        #expect(stable.edSignature == "c2ln")
        #expect(stable.sha256 == "abcdef")
        #expect(releases.first?.channel == "beta")
    }

    @Test func picksTheNewestStableReleaseThisMacCanRun() {
        let releases = SparkleFeed.releases(in: Data(Self.feed.utf8))
        let sequoia = OperatingSystemVersion(majorVersion: 15, minorVersion: 4, patchVersion: 0)
        #expect(SparkleFeed.latestStable(in: releases, systemVersion: sequoia)?.version == "6.5.2")
        let sonoma = OperatingSystemVersion(majorVersion: 13, minorVersion: 0, patchVersion: 0)
        #expect(SparkleFeed.latestStable(in: releases, systemVersion: sonoma)?.version == "6.4.0")
        #expect(SparkleFeed.latestStable(in: [], systemVersion: sequoia) == nil)
    }

    @Test func installStepsSayWhatsHappening() {
        #expect(VPNInstallStep.downloading(fraction: 0.4, total: 125_000_000).detail == "50 of 125 MB")
        #expect(VPNInstallStep.downloading(fraction: 0.4, total: nil).detail == nil)
        #expect(VPNInstallStep.checking.isWorking)
        #expect(!VPNInstallStep.installed.isWorking)
        #expect(!VPNInstallStep.failed("No").isWorking)
        #expect(VPNProvider.protonCodeRequirement.contains("ch.protonvpn.mac"))
        #expect(VPNProvider.protonCodeRequirement.contains("J6S6Q257EK"))
    }
}
