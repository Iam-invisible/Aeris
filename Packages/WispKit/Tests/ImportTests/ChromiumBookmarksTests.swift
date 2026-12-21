import Foundation
import Testing
@testable import Import

@Suite("Chromium bookmarks")
struct ChromiumBookmarksTests {
    static let file = """
    {
      "checksum": "x", "version": 1,
      "roots": {
        "bookmark_bar": { "type": "folder", "name": "Bookmarks bar", "children": [
          { "type": "url", "name": "Top", "url": "https://top.example/" },
          { "type": "folder", "name": "Work", "children": [
            { "type": "url", "name": "Docs", "url": "https://docs.example/" },
            { "type": "folder", "name": "Deep", "children": [
              { "type": "url", "name": "Deeper", "url": "http://deep.example/x?y=1" }
            ]},
            { "type": "url", "name": "Settings", "url": "chrome://settings" },
            { "type": "url", "name": "Script", "url": "javascript:void(0)" }
          ]}
        ]},
        "other": { "type": "folder", "name": "Other bookmarks", "children": [
          { "type": "url", "name": "Other", "url": "https://other.example/" }
        ]},
        "synced": { "type": "folder", "name": "Mobile bookmarks", "children": [
          { "type": "url", "name": "Phone", "url": "https://phone.example/" }
        ]},
        "custom_root": { "speedDial": { "type": "folder", "children": [] } }
      }
    }
    """

    @Test func readsFoldersWithoutRootNames() throws {
        let bookmarks = try ChromiumBookmarksReader.read(Data(Self.file.utf8))
        #expect(bookmarks.map(\.title) == ["Top", "Docs", "Deeper", "Other", "Phone"])
        #expect(bookmarks[0].folder == [])
        #expect(bookmarks[1].folder == ["Work"])
        #expect(bookmarks[2].folder == ["Work", "Deep"])
        #expect(bookmarks[2].url.absoluteString == "http://deep.example/x?y=1")
        #expect(bookmarks[3].folder == [])
        #expect(bookmarks[4].folder == [])
        #expect(bookmarks.allSatisfy { !$0.isFavorite })
    }

    @Test func rejectsNonBookmarkJSON() {
        #expect(throws: (any Error).self) { try ChromiumBookmarksReader.read(Data("[1,2]".utf8)) }
        #expect(throws: (any Error).self) { try ChromiumBookmarksReader.read(Data("not json".utf8)) }
    }
}
