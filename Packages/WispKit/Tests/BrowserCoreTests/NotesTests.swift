import Foundation
import Testing
@testable import BrowserCore

@Suite("Notes and clipboard")
struct NotesTests {
    private func url(_ string: String) -> URL { URL(string: string)! }
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func settingAndRemovingNotes() {
        var file = NotesFile()
        file.setNote("Remember the coupon", for: "shop.example.com", at: date)
        file.setNote("Docs tips", for: "docs.example.com", at: date.addingTimeInterval(10))
        #expect(file.siteNotes["shop.example.com"]?.text == "Remember the coupon")
        #expect(file.sitesWithNotes.map(\.site) == ["docs.example.com", "shop.example.com"])
        file.setNote("  \n ", for: "shop.example.com", at: date)
        #expect(file.siteNotes["shop.example.com"] == nil)
        #expect(file.sitesWithNotes.count == 1)
    }

    @Test func fileRoundTripsWithOwnerOnlyPermissions() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("wisp-notes-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appendingPathComponent("nested/notes.json")
        #expect(try NotesFile.load(from: fileURL) == NotesFile())

        var file = NotesFile(scratchpad: "Groceries")
        file.setNote("A note", for: "example.com", at: Date(timeIntervalSince1970: 1_700_000_000.5))
        try file.save(to: fileURL)
        #expect(try NotesFile.load(from: fileURL) == file)
        let permissions = try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? Int
        #expect(permissions == 0o600)

        // Saving again replaces the file and keeps it private, leaving no temporary files behind.
        file.scratchpad = "Groceries and more"
        try file.save(to: fileURL)
        #expect(try NotesFile.load(from: fileURL).scratchpad == "Groceries and more")
        let again = try FileManager.default.attributesOfItem(atPath: fileURL.path)[.posixPermissions] as? Int
        #expect(again == 0o600)
        let contents = try FileManager.default.contentsOfDirectory(atPath: fileURL.deletingLastPathComponent().path)
        #expect(contents == ["notes.json"])
    }

    @Test func decodingToleratesMissingKeys() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let empty = try decoder.decode(NotesFile.self, from: Data("{}".utf8))
        #expect(empty == NotesFile())
        let partial = try decoder.decode(NotesFile.self, from: Data(#"{"siteNotes":{"a.com":{"text":"hi"}}}"#.utf8))
        #expect(partial.scratchpad == "")
        #expect(partial.siteNotes["a.com"]?.text == "hi")
    }

    @Test func noteKeys() {
        #expect(NoteSite.key(for: url("https://www.Example.com/page")) == "example.com")
        #expect(NoteSite.key(for: url("https://docs.example.com/")) == "docs.example.com")
        #expect(NoteSite.key(for: url("about:blank")) == nil)
        #expect(NoteSite.key(for: url("file:///tmp/a.html")) == nil)
    }

    @Test func quotingASelection() {
        let page = url("https://example.com/article")
        #expect(NoteSite.quote("  First line\nSecond line \n", title: "An article", url: page)
            == "> First line\n> Second line\n— An article (https://example.com/article)\n")
        #expect(NoteSite.quote("One\n\nTwo", title: " ", url: page) == "> One\n>\n> Two\n— https://example.com/article\n")
    }

    @Test func appendingAddsABlankLine() {
        #expect(NoteSite.appending("new", to: "") == "new")
        #expect(NoteSite.appending("new", to: "old") == "old\n\nnew")
        #expect(NoteSite.appending("new", to: "old\n") == "old\n\nnew")
        #expect(NoteSite.appending("new", to: "old\n\n") == "old\n\nnew")
    }

    @Test func clipboardHistoryKeepsNewestFirstWithoutDuplicates() {
        var history = ClipboardHistory(limit: 3)
        history.add("  one  ", at: date)
        history.add("", at: date)
        history.add("   ", at: date)
        history.add(String(repeating: "x", count: 20_001), at: date)
        history.add("two", at: date.addingTimeInterval(1))
        let firstID = history.items.last?.id
        history.add("one", at: date.addingTimeInterval(2))
        #expect(history.items.map(\.text) == ["one", "two"])
        #expect(history.items.first?.id == firstID)
        #expect(history.items.first?.copied == date.addingTimeInterval(2))
        history.add("three", at: date.addingTimeInterval(3))
        history.add("four", at: date.addingTimeInterval(4))
        #expect(history.items.map(\.text) == ["four", "three", "one"])

        let removed = history.items[1].id
        history.remove(id: removed)
        #expect(history.items.map(\.text) == ["four", "one"])
        history.clear()
        #expect(history.items.isEmpty)
        #expect(ClipboardHistory().limit == 50)
    }

    @Test func clipboardLinksAndSearch() {
        var history = ClipboardHistory()
        history.add("https://example.com/page?q=1", at: date)
        history.add("Meeting notes for Café Monday", at: date.addingTimeInterval(1))
        history.add("see https://example.com and more", at: date.addingTimeInterval(2))
        #expect(history.items.map(\.isLink) == [false, false, true])
        #expect(!ClipboardItem(text: "ftp://example.com", copied: date).isLink)
        #expect(history.matching("cafe MONDAY", limit: 10).map(\.text) == ["Meeting notes for Café Monday"])
        #expect(history.matching("example", limit: 10).count == 2)
        #expect(history.matching("example", limit: 1).count == 1)
        #expect(history.matching("", limit: 2).count == 2)
        #expect(history.matching("nothing here", limit: 10).isEmpty)
    }

    @Test func clipboardPolicy() {
        #expect(ClipboardPolicy.shouldKeep(types: ["public.utf8-plain-text"]))
        #expect(!ClipboardPolicy.shouldKeep(types: ["public.utf8-plain-text", "org.nspasteboard.ConcealedType"]))
        #expect(!ClipboardPolicy.shouldKeep(types: ["com.agilebits.onepassword"]))

        #expect(ClipboardPolicy.looksSecret("123456"))
        #expect(ClipboardPolicy.looksSecret(" 12345678 "))
        #expect(!ClipboardPolicy.looksSecret("12345"))
        #expect(!ClipboardPolicy.looksSecret("123456789"))
        #expect(!ClipboardPolicy.looksSecret("123 456"))
        #expect(ClipboardPolicy.looksSecret("aB3dE5gH7jK9mN1pQ3sT"))
        #expect(!ClipboardPolicy.looksSecret("abcdefghijklmnopqrstu1"))
        #expect(!ClipboardPolicy.looksSecret("Short1Aa"))
        #expect(!ClipboardPolicy.looksSecret("A perfectly Normal sentence 2024"))
        #expect(!ClipboardPolicy.looksSecret("https://www.youtube.com/watch?v=dQw4w9WgXcQ"))
    }
}
