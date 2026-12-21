import BrowserCore
import Foundation
import Testing
import WebKit
@testable import Shields

/// Runs the real updater against local list files (file:// URLs) and WebKit's real compiler.
@MainActor
@Suite("Shields updater", .serialized)
struct ShieldsUpdaterTests {
    @Test func downloadsConvertsAndCompiles() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-shields-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let listURL = root.appendingPathComponent("list.txt")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let filters = ["! Title: test", "##.ad-banner", "example.com##.promo", "||ads.example^", "@@||ads.example/ok.js",
                       "example.com##+js(set, adsBlocked, false)"]
            + (0..<30).map { "||tracker\($0).example^" }
        try filters.joined(separator: "\n").write(to: listURL, atomically: true, encoding: .utf8)

        let source = FilterListSource(id: "test", name: "Test", url: listURL)
        let directory = root.appendingPathComponent("Shields")
        let request = ShieldsUpdateRequest(directory: directory, groups: [.blocking: [source]], force: false)
        let now = Date()
        let state = try await ShieldsUpdater.run(request, now: now)

        let group = try #require(state.groups["blocking"])
        // "##.ad-banner" is served per page from the generic-hiding index, so it needs no WebKit list.
        #expect(group.identifiers == ["blocking.hide-site-0", "blocking.network-0"])
        let index = try #require(ShieldsFiles(directory: directory).loadGenericHiding(for: .blocking))
        #expect(index.css(for: [".ad-banner"], on: URL(string: "https://a.com/")) == ".ad-banner{display:none!important}\n")
        let scriptlets = try #require(ShieldsFiles(directory: directory).loadScriptlets(for: .blocking))
        #expect(scriptlets.calls(for: URL(string: "https://example.com/")).map(\.name) == ["set-constant"])
        #expect(group.ruleCount > 30)
        #expect(state.sources["test"]?.lineCount == filters.count - 1)

        let store = try #require(WKContentRuleListStore(url: ShieldsFiles(directory: directory).compiledDirectory))
        for identifier in group.identifiers {
            #expect(try await store.contentRuleList(forIdentifier: identifier) != nil)
        }
        #expect(ShieldsFiles(directory: directory).loadState() == state)

        // Nothing due an hour later: no work.
        let again = try await ShieldsUpdater.run(request, now: now.addingTimeInterval(3600))
        #expect(again.groups["blocking"]?.compiled == group.compiled)
    }

    @Test func followsIncludesNextToTheList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-shields-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let main = ["! Title: main", "!#include extra.txt", "!#if env_mobile", "!#include mobile.txt", "!#endif"]
            + (0..<30).map { "||tracker\($0).example^" }
        try main.joined(separator: "\n").write(to: root.appendingPathComponent("main.txt"), atomically: true, encoding: .utf8)
        try "example.com##+js(trusted-rpfr, a, b, c)\n".write(to: root.appendingPathComponent("extra.txt"),
                                                            atomically: true, encoding: .utf8)
        try "mobile.example##+js(nowoif)\n".write(to: root.appendingPathComponent("mobile.txt"), atomically: true,
                                                  encoding: .utf8)
        let source = FilterListSource(id: "main", name: "Main", url: root.appendingPathComponent("main.txt"),
                                      isTrusted: true)
        let directory = root.appendingPathComponent("Shields")
        let state = try await ShieldsUpdater.run(ShieldsUpdateRequest(directory: directory, groups: [.blocking: [source]],
                                                                      force: false))
        #expect(Set(state.sources.keys) == ["main", "main+extra"])
        let scriptlets = try #require(ShieldsFiles(directory: directory).loadScriptlets(for: .blocking))
        #expect(scriptlets.calls(for: URL(string: "https://example.com/")).map(\.name) == ["trusted-replace-fetch-response"])
        #expect(scriptlets.calls(for: URL(string: "https://mobile.example/")).isEmpty)

        // A list limited to some sites (Standard's YouTube slice) doesn't fetch what it includes.
        let limited = ShieldsUpdateRequest(directory: root.appendingPathComponent("Limited"),
                                           groups: [.blocking: [source.limited(to: ["example.com"])]], force: false)
        #expect(Set(try await ShieldsUpdater.run(limited).sources.keys) == ["main"])
        // Nor does a list that isn't uBO's own (EasyList Cookie includes consent-cookie rules).
        var untrusted = source
        untrusted.isTrusted = false
        let other = ShieldsUpdateRequest(directory: root.appendingPathComponent("Untrusted"),
                                         groups: [.blocking: [untrusted]], force: false)
        #expect(Set(try await ShieldsUpdater.run(other).sources.keys) == ["main"])
    }

    @Test func aRuleWebKitRejectsDoesNotSinkItsList() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-shields-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try #require(WKContentRuleListStore(url: root))
        let good = (0..<40).map { #"{"trigger":{"url-filter":"tracker\#($0)\\.example"},"action":{"type":"block"}}"# }
        let bad = #"{"trigger":{"url-filter":"a$$"},"action":{"type":"block"}}"#
        let json = "[" + (good.prefix(17) + [bad] + good.dropFirst(17)).joined(separator: ",") + "]"
        await #expect(throws: (any Error).self) {
            try await store.compileContentRuleList(forIdentifier: "t", encodedContentRuleList: json)
        }
        try await ShieldsUpdater.compileSkippingInvalidRules("t", json: json, store: store)
        #expect(try await store.contentRuleList(forIdentifier: "t") != nil)
        #expect(try await store.availableIdentifiers() == ["t"])
    }

    @Test func tooShortDownloadIsRejected() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-shields-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let listURL = root.appendingPathComponent("portal.txt")
        try "<html>Sign in to Wi-Fi</html>".write(to: listURL, atomically: true, encoding: .utf8)
        let request = ShieldsUpdateRequest(directory: root.appendingPathComponent("Shields"),
                                           groups: [.blocking: [FilterListSource(id: "x", name: "X", url: listURL)]],
                                           force: false)
        await #expect(throws: ShieldsUpdater.Failure.self) { try await ShieldsUpdater.run(request) }
    }
}
