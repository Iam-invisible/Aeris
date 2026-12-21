import Foundation
import Testing
@testable import BrowserCore

@Suite("Command bar preconnect")
struct PreconnectTargetTests {
    let github = URL(string: "https://github.com/apple/swift?tab=readme")!

    func entry(_ url: URL) -> HistoryEntry {
        HistoryEntry(id: 1, url: url, title: "", visitCount: 1, typedCount: 0, lastVisit: .now)
    }

    @Test func pagesFromHistoryConnectToTheirServerOnly() {
        let target = PrefetchPolicy.preconnectTarget(top: .page(url: github, title: "", source: .history),
                                                     typedText: "g", history: [], bookmarks: [])
        #expect(target == URL(string: "https://github.com/"))
    }

    @Test func typedAddressesNeedHistoryOrABookmark() {
        // Half-typed and never visited: nothing is contacted.
        #expect(PrefetchPolicy.preconnectTarget(top: .open(URL(string: "https://exam.com")!), typedText: "exam.com",
                                                history: [], bookmarks: []) == nil)
        #expect(PrefetchPolicy.preconnectTarget(top: .open(github), typedText: "github.com",
                                                history: [entry(github)], bookmarks: []) == URL(string: "https://github.com/"))
        let mark = Bookmark(id: 1, url: github, title: "", isFavorite: false, position: 0, created: .now)
        #expect(PrefetchPolicy.preconnectTarget(top: .open(github), typedText: "github.com",
                                                history: [], bookmarks: [mark]) == URL(string: "https://github.com/"))
    }

    @Test func searchesWarmTheSearchEngineWithoutTheQuery() {
        let target = PrefetchPolicy.preconnectTarget(top: .search(query: "secret plans", engine: .duckDuckGo),
                                                     typedText: "secret plans", history: [], bookmarks: [])
        #expect(target == URL(string: "https://duckduckgo.com/"))
        #expect(PrefetchPolicy.preconnectTarget(top: .searchSuggestion(query: "swift", engine: .google), typedText: "sw",
                                                history: [], bookmarks: []) == URL(string: "https://www.google.com/"))
    }

    @Test func nothingForEmptyTextOrNonPageRows() {
        #expect(PrefetchPolicy.preconnectTarget(top: .page(url: github, title: "", source: .history), typedText: "  ",
                                                history: [], bookmarks: []) == nil)
        #expect(PrefetchPolicy.preconnectTarget(top: .clipboard(text: "x"), typedText: "x", history: [], bookmarks: []) == nil)
        #expect(PrefetchPolicy.preconnectTarget(top: nil, typedText: "x", history: [], bookmarks: []) == nil)
    }

    @Test func originKeepsSchemeHostAndPort() {
        #expect(PrefetchPolicy.origin(of: URL(string: "http://localhost:8080/a/b?c=d#e")!) == URL(string: "http://localhost:8080/"))
        #expect(PrefetchPolicy.origin(of: URL(string: "HTTPS://Example.com/x")!)?.scheme == "https")
        #expect(PrefetchPolicy.origin(of: URL(string: "mailto:someone@example.com")!) == nil)
        #expect(PrefetchPolicy.origin(of: URL(string: "file:///tmp/a.html")!) == nil)
    }
}

@Suite("Sleep snapshots on disk")
struct SleepSnapshotStoreTests {
    func makeStore() -> SleepSnapshotStore {
        SleepSnapshotStore(directory: FileManager.default.temporaryDirectory
            .appending(path: "wisp-snapshots-\(UUID().uuidString)", directoryHint: .isDirectory))
    }

    @Test func savesReadsAndRemoves() {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let id = UUID()
        #expect(store.read(for: id) == nil)
        store.save(Data([1, 2, 3]), for: id)
        // The read waits for the queued save.
        #expect(store.read(for: id) == Data([1, 2, 3]))
        store.remove(for: id)
        #expect(store.read(for: id) == nil)
    }

    @Test func pruneKeepsOnlyTabsStillAsleep() {
        let store = makeStore()
        defer { try? FileManager.default.removeItem(at: store.directory) }
        let asleep = UUID(), closed = UUID()
        store.save(Data([1]), for: asleep)
        store.save(Data([2]), for: closed)
        store.prune(keeping: [asleep])
        store.flush()
        #expect(store.read(for: asleep) == Data([1]))
        #expect(store.read(for: closed) == nil)
        store.removeAll()
        #expect(store.read(for: asleep) == nil)
    }
}
