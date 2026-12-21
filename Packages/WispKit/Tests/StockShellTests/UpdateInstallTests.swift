import AppKit
import BrowserCore
import CryptoKit
import Testing
import WebEngine
@testable import StockShell

@MainActor struct UpdateInstallTests {
    @Test func sessionsKeepPrivateAndRegularWindowsSeparate() throws {
        _ = NSApplication.shared
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let app = StockApplication(shelf: ModShelf(feed: ModFeed(source: nil, items: []), root: root), libraryURL: nil)
        let space = UUID()
        for index in 0...2 {
            let profile: WebProfile = index == 1 ? .makePrivate(disposable: true) : .standard
            let window = StockWindow(app: app, profile: profile, spaceID: index == 2 ? space : nil)
            app.windows.append(window)
            let link = URL(string: "https://example.invalid/\(index)")
            window.newTab(link, background: true).tab.title = "Saved"
            window.newTab()
            window.newTab(link, background: true).tab.isPinned = true
        }
        let session = try UpdateSession(app: app, frontWindow: app.windows[1])
        let bytes = try PropertyListEncoder().encode(session)
        let copy = try PropertyListDecoder().decode(UpdateSession.self, from: bytes)
        #expect(copy.valid && copy.front == 1)
        #expect(copy.windows.map(\.isPrivate) == [false, true, false])
        #expect(copy.windows[2].space == space)
        for window in copy.windows {
            #expect(window.selected == 1)
            #expect(window.tabs.count == 3)
            #expect(window.tabs[0].title == "Saved")
            #expect(window.tabs[1].url == nil)
            #expect(window.tabs[2].pinned && window.tabs[2].url == window.tabs[0].url)
        }
        app.windows[1].tabs[0].tab.url = URL(string: "javascript:void(0)")
        #expect(throws: UpdateFailure.unsupportedPage) { try UpdateSession(app: app, frontWindow: app.windows[1]) }
    }

    @Test func rejectsWrongHashBeforeOpeningAnArchive() throws {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let package = try UpdatePackage(for: root)
        defer { package.discard() }
        let file = package.directory.appending(path: "Aeris-macOS.zip")
        try Data([0, 1, 2]).write(to: file)
        let release = try AerisRelease.decode(Data(#"""
        [{"tag_name":"v0.1.0-preview.5","draft":false,"prerelease":true,
          "assets":[{"name":"Aeris-macOS.zip","state":"uploaded","size":3,"digest":"sha256:bad"}]}]
        """#.utf8))[0]
        #expect(throws: UpdateFailure.archive) { try package.prepare(file, release: release, installed: root) }
        #expect(!FileManager.default.fileExists(atPath: package.candidate.path))
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["AERIS_TEST_GITHUB"] != nil))
    func actualGitHubArchive() async throws {
        let previous = try #require(AerisVersion("v0.1.0-preview.3"))
        let records = try await AppUpdates(version: previous).fetch()
        let offer = try #require(AerisRelease.newest(in: records, after: previous))
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let package = try UpdatePackage(for: root)
        defer { package.discard() }
        let file = try await package.download(offer)
        let data = try Data(contentsOf: file)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        try #require(offer.digest == "sha256:" + hash)
        if file.pathExtension == "zip" {
            try package.extract(file)
            let info = try Data(contentsOf: package.candidate.appending(path: "Contents/Info.plist"))
            let fields = try PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
            #expect(fields?["AerisReleaseTag"] as? String == offer.version.tag)
        }
    }
}
