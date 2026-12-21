import AppKit
import BrowserCore
import SwiftUI
import Testing
@testable import StockShell

@MainActor struct AppUpdatesTests {
    private func fixture() throws -> [AerisRelease] {
        try AerisRelease.decode(Data(#"""
        [{"tag_name":"v0.1.0-preview.5","draft":false,"prerelease":true,
          "body":"## What’s New\n- Reopen a closed tab from the File menu.\n- Find saved pages faster with bookmark search.\n- The wing animation now follows your motion settings.",
          "assets":[{"name":"Aeris-macOS.zip","state":"uploaded","size":123}]}]
        """#.utf8))
    }

    @Test func promptTimingSkipAndUpgrade() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let records = try fixture()
        let installed = try #require(AerisVersion("v0.1.0-preview.4"))
        let checker = AppUpdates(version: installed, defaults: defaults) { records }
        let now = Date()
        guard case .available(let offer) = await checker.automatic(now: now) else {
            Issue.record("No update offered")
            return
        }
        #expect(offer.version.preview == 5)
        #expect(await checker.automatic(now: now.addingTimeInterval(100)) == nil)
        #expect(await checker.automatic(now: now.addingTimeInterval(21601)) != nil)
        checker.skip(offer)
        #expect(await checker.automatic(now: now.addingTimeInterval(43202)) == nil)
        let upgraded = AppUpdates(version: offer.version, defaults: defaults) { records }
        guard case .installed(let current) = await upgraded.automatic(now: now.addingTimeInterval(43203)) else {
            Issue.record("Missing post-upgrade notes")
            return
        }
        #expect(current == offer)
        #expect(await upgraded.automatic(now: now.addingTimeInterval(68000)) == nil)
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["AERIS_TEST_GITHUB"] != nil))
    func publicRelease() async throws {
        let version = try #require(AerisVersion("v0.1.0-preview.4"))
        let releases = try await AppUpdates(version: version).fetch()
        #expect(releases.contains { $0.version == version && !$0.notes.isEmpty })
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["WISP_MOD_SCREENSHOTS"] != nil))
    func renderPrompt() async throws {
        _ = NSApplication.shared
        let out = try #require(ProcessInfo.processInfo.environment["WISP_MOD_SCREENSHOTS"])
        let records = try fixture()
        let version = try #require(AerisVersion("v0.1.0-preview.4"))
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let checker = AppUpdates(version: version, defaults: defaults) { records }
        let view = UpdateSheet(prompt: .check, updates: checker) { _ in Issue.record("Unexpected download") }
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: .init(x: -4200, y: 0, width: 466, height: 470),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.orderOut(nil); window.contentView = nil }
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(400))
        window.setContentSize(host.fittingSize)
        for (name, appearance) in [("update", NSAppearance.Name.darkAqua), ("update-light", .aqua)] {
            window.appearance = NSAppearance(named: appearance)
            try await Task.sleep(for: .milliseconds(200))
            host.layoutSubtreeIfNeeded()
            let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: rep)
            try rep.representation(using: .png, properties: [:])?.write(to: URL(filePath: out).appending(path: name + ".png"))
        }
    }
}
