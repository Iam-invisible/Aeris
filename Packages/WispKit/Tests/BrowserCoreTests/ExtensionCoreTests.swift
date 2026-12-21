import Foundation
import Testing
@testable import BrowserCore

@Suite("Chrome Web Store")
struct ChromeWebStoreTests {
    let id = "bcjindcccaagfpapjjmafapmmgkkhgoa"

    @Test func findsTheIdOnStorePages() {
        func parse(_ text: String) -> String? { ChromeWebStore.extensionID(from: URL(string: text)) }
        #expect(parse("https://chromewebstore.google.com/detail/json-formatter/\(id)") == id)
        #expect(parse("https://chromewebstore.google.com/detail/json-formatter/\(id)?hl=en&pli=1") == id)
        #expect(parse("https://chromewebstore.google.com/detail/\(id)") == id)
        #expect(parse("https://chrome.google.com/webstore/detail/json-formatter/\(id)") == id)
        #expect(parse("https://chromewebstore.google.com/category/extensions") == nil)
        #expect(parse("https://chromewebstore.google.com/detail/json-formatter/notanid") == nil)
        #expect(parse("https://example.com/detail/x/\(id)") == nil)
        #expect(ChromeWebStore.isExtensionID(id))
        #expect(!ChromeWebStore.isExtensionID("bcjindcccaagfpapjjmafapmmgkkhgoz"))
    }

    @Test func buildsServiceAddresses() {
        let download = ChromeWebStore.downloadURL(id: id).absoluteString
        #expect(download.hasPrefix("https://clients2.google.com/service/update2/crx?response=redirect&"))
        #expect(download.contains("x=id%3D\(id)%26installsource%3Dondemand%26uc"))
        let check = ChromeWebStore.updateCheckURL([(id, "1.0"), ("aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", "2.3.4")]).absoluteString
        #expect(check.contains("x=id%3D\(id)%26v%3D1.0%26uc"))
        #expect(check.contains("x=id%3Daaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa%26v%3D2.3.4%26uc"))
        #expect(check.contains("prodversion=\(ChromeWebStore.chromeVersion)"))
    }

    @Test func readsUpdateReplies() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gupdate xmlns="http://www.google.com/update2/response" protocol="2.0" server="prod">
          <daystart elapsed_days="7000" elapsed_seconds="100"/>
          <app appid="\(id)" cohort="1::" status="ok">
            <updatecheck codebase="https://clients2.googleusercontent.com/crx/blobs/abc/extension_0_9.crx" fp="1.x" hash_sha256="00" size="100" status="ok" version="0.9"/>
          </app>
          <app appid="aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" status="ok"><updatecheck status="noupdate"/></app>
          <app appid="bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb" status="ok">
            <updatecheck codebase="http://insecure.test/x.crx" status="ok" version="9"/>
          </app>
        </gupdate>
        """
        let updates = ExtensionUpdateResponse.updates(from: Data(xml.utf8))
        #expect(updates.map(\.id) == [id])
        #expect(updates.first?.version == "0.9")
        #expect(updates.first?.packageURL.host() == "clients2.googleusercontent.com")
    }

    @Test func comparesVersions() {
        #expect(ExtensionVersion.isNewer("1.10", than: "1.9"))
        #expect(ExtensionVersion.isNewer("2", than: "1.9.9.9"))
        #expect(!ExtensionVersion.isNewer("1.0", than: "1"))
        #expect(!ExtensionVersion.isNewer("1.2.3", than: "1.2.4"))
    }
}

@Suite("Extension registry")
struct ExtensionRegistryTests {
    @Test func reinstallKeepsTheUsersChoices() throws {
        var registry = ExtensionRegistry()
        var record = ExtensionRecord(id: "a", name: "A", version: "1", source: .webStore)
        registry.upsert(record)
        registry.update("a") { $0.isPinned = true; $0.isEnabled = false }
        record.version = "2"
        registry.upsert(record)
        #expect(registry.record("a")?.version == "2")
        #expect(registry.record("a")?.isPinned == true)
        #expect(registry.record("a")?.isEnabled == false)

        let folder = ExtensionRecord(id: "folder-1", name: "Dev", version: "0.1",
                                     source: .folder(URL(fileURLWithPath: "/tmp/dev")))
        registry.upsert(folder)
        let file = ExtensionRegistryFile(url: FileManager.default.temporaryDirectory
            .appendingPathComponent("ext-\(UUID())").appendingPathComponent("extensions.json"))
        try file.save(registry)
        #expect(file.load() == registry)
        registry.remove("a")
        #expect(registry.records.map(\.id) == ["folder-1"])
        try? FileManager.default.removeItem(at: file.url.deletingLastPathComponent())
    }

    @Test func checksForUpdatesDaily() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
        var registry = ExtensionRegistry(records: [ExtensionRecord(id: "a", name: "A", version: "1", source: .webStore)])
        #expect(registry.needsUpdateCheck(now: now))
        registry.lastUpdateCheck = now.addingTimeInterval(-3600)
        #expect(!registry.needsUpdateCheck(now: now))
        registry.lastUpdateCheck = now.addingTimeInterval(-25 * 3600)
        #expect(registry.needsUpdateCheck(now: now))
        #expect(!ExtensionRegistry().needsUpdateCheck(now: now))
    }
}

@Suite("Extension permissions")
struct ExtensionPermissionTests {
    @Test func describesWhatAnExtensionCanDo() {
        #expect(ExtensionPermissionSummary.lines(permissions: ["storage", "tabs"], sitePatterns: ["<all_urls>"])
                == ["Read and change all your data on all websites", "Read your browsing history"])
        #expect(ExtensionPermissionSummary.lines(permissions: ["tabs", "webNavigation"], sitePatterns: ["*://*/*"])
                == ["Read and change all your data on all websites", "Read your browsing history"])
        #expect(ExtensionPermissionSummary.lines(permissions: [], sitePatterns: ["https://*.github.com/*", "https://gitlab.com/*"])
                == ["Read and change your data on github.com and gitlab.com"])
        let many: Set<String> = ["https://a.test/*", "https://b.test/*", "https://c.test/*", "https://d.test/*"]
        #expect(ExtensionPermissionSummary.lines(permissions: [], sitePatterns: many)
                == ["Read and change your data on 4 websites, including a.test and b.test"])
        #expect(ExtensionPermissionSummary.lines(permissions: ["storage", "alarms"], sitePatterns: []).isEmpty)
    }
}

@Suite("Extension tab events")
struct ExtensionTabChangesTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()

    func snapshot(_ order: [UUID], active: UUID? = nil, titles: [UUID: String] = [:],
                  loading: Set<UUID> = []) -> ExtensionWindowSnapshot {
        var tabs: [UUID: ExtensionTabState] = [:]
        for id in order {
            tabs[id] = ExtensionTabState(url: URL(string: "https://example.com"), title: titles[id] ?? "Page",
                                         isLoading: loading.contains(id), isPinned: false)
        }
        return ExtensionWindowSnapshot(order: order, active: active, tabs: tabs)
    }

    @Test func noChangeMeansNoEvents() {
        let s = snapshot([a, b], active: a)
        #expect(ExtensionTabChanges.between(s, s).isEmpty)
    }

    @Test func opensClosesAndActivates() {
        let changes = ExtensionTabChanges.between(snapshot([a, b], active: b), snapshot([a, c], active: c))
        #expect(changes.closed == [b])
        #expect(changes.opened == [c])
        #expect(changes.moved.isEmpty)
        // The previous tab was closed, so there's no previous tab to report.
        #expect(changes.activated == .init(id: c, previous: nil))
    }

    @Test func aDragReportsOnlyTheDraggedTab() {
        let changes = ExtensionTabChanges.between(snapshot([a, b, c, d]), snapshot([b, c, d, a]))
        #expect(changes.moved == [.init(id: a, from: 0)])
        #expect(changes.opened.isEmpty && changes.closed.isEmpty)
    }

    @Test func reportsPropertyChanges() {
        let old = snapshot([a, b], active: a)
        let new = snapshot([a, b], active: b, titles: [a: "New title"], loading: [b])
        let changes = ExtensionTabChanges.between(old, new)
        #expect(changes.changed == [.init(id: a, properties: .title), .init(id: b, properties: .loading)])
        #expect(changes.activated == .init(id: b, previous: a))
    }
}

@Suite("Extension compatibility shim")
struct ExtensionCompatShimTests {
    func edits(_ manifest: String, files: [String: String]) -> [String: String] {
        ExtensionCompatShim.edits(manifest: Data(manifest.utf8)) { files[$0] }
    }

    @Test func classicBackgroundsGetTheShimFirst() {
        let worker = edits(#"{"background": {"service_worker": "./bg.js"}}"#, files: ["bg.js": "start();"])
        #expect(worker.keys.sorted() == ["bg.js"])
        #expect(worker["bg.js"]!.hasPrefix(ExtensionCompatShim.marker))
        #expect(worker["bg.js"]!.hasSuffix("start();"))
        #expect(worker["bg.js"]!.contains("onHistoryStateUpdated"))

        let scripts = edits(#"{"background": {"scripts": ["/lib.js", "bg.js"]}}"#, files: ["lib.js": "lib();"])
        #expect(scripts.keys.sorted() == ["lib.js"])
    }

    @Test func moduleBackgroundsImportItFirst() {
        let result = edits(#"{"background": {"service_worker": "background/main.js", "type": "module"}}"#,
                           files: ["background/main.js": "import './a.js';\nstart();"])
        #expect(result.keys.sorted() == [ExtensionCompatShim.fileName, "background/main.js"])
        #expect(result["background/main.js"] == "\(ExtensionCompatShim.marker) import \"/_wisp_compat.js\";\nimport './a.js';\nstart();")
        #expect(result[ExtensionCompatShim.fileName] == ExtensionCompatShim.source)
    }

    @Test func leavesEverythingElseAlone() {
        #expect(edits(#"{"name": "No background"}"#, files: [:]).isEmpty)
        #expect(edits(#"{"background": {"page": "bg.html"}}"#, files: ["bg.html": ""]).isEmpty)
        #expect(edits(#"{"background": {"service_worker": "bg.js"}}"#, files: [:]).isEmpty) // missing file
        #expect(edits(#"{"background": {"service_worker": "../bg.js"}}"#, files: ["../bg.js": "x"]).isEmpty)
        #expect(edits("not json", files: [:]).isEmpty)
        // Already shimmed: loading again changes nothing.
        let once = edits(#"{"background": {"service_worker": "bg.js"}}"#, files: ["bg.js": "start();"])
        #expect(edits(#"{"background": {"service_worker": "bg.js"}}"#, files: ["bg.js": once["bg.js"]!]).isEmpty)
    }
}
