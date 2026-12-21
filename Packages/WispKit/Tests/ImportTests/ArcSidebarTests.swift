import Foundation
import Testing
@testable import Import

@Suite("Arc sidebar")
struct ArcSidebarTests {
    static func tab(_ id: String, parent: String, url: String, title: String, custom: String? = nil) -> [String: Any] {
        ["id": id, "parentID": parent, "childrenIds": [String](), "title": custom ?? NSNull(),
         "data": ["tab": ["savedURL": url, "savedTitle": title]]]
    }

    static func item(_ id: String, parent: String?, children: [String], data: [String: Any]) -> [String: Any] {
        ["id": id, "parentID": parent ?? NSNull(), "childrenIds": children, "title": NSNull(), "data": data]
    }

    /// Arc's flat `id, object, id, object` encoding.
    static func flat(_ objects: [[String: Any]]) -> [Any] {
        objects.flatMap { [$0["id"]!, $0] }
    }

    static func sidebar() throws -> Data {
        let custom: [String: Any] = ["custom": ["_0": ["directoryBasename": "Profile 1", "machineID": "m"]]]
        let spaces: [[String: Any]] = [
            ["id": "space-work", "title": "Work", "profile": ["default": true],
             "customInfo": ["iconType": ["emoji_v2": "💼"]],
             "containerIDs": ["pinned", "work-pinned", "unpinned", "work-unpinned"]],
            ["id": "space-home", "title": "Home", "profile": ["default": true],
             "customInfo": ["iconType": ["icon": "house"]],
             "containerIDs": ["unpinned", "home-unpinned", "pinned", "home-pinned"]],
            ["id": "space-empty", "title": "Empty", "profile": ["default": true],
             "containerIDs": ["pinned", "empty-pinned", "unpinned", "empty-unpinned"]],
            ["id": "space-other", "title": "Other profile", "profile": custom,
             "customInfo": ["iconType": ["emoji": 127_881]],
             "containerIDs": ["pinned", "other-pinned", "unpinned", "other-unpinned"]],
        ]
        let items: [[String: Any]] = [
            item("work-pinned", parent: nil, children: ["folder", "w1", "split"],
                 data: ["itemContainer": ["containerType": ["spaceItems": ["_0": "space-work"]]]]),
            item("folder", parent: "work-pinned", children: ["f1", "subfolder"], data: ["list": [String: Any]()]),
            tab("f1", parent: "folder", url: "https://folder.example/", title: "In folder"),
            item("subfolder", parent: "folder", children: ["f2"], data: ["list": [String: Any]()]),
            tab("f2", parent: "subfolder", url: "https://deep.example/", title: "Saved", custom: "Renamed"),
            tab("w1", parent: "work-pinned", url: "https://pinned.example/", title: "Pinned"),
            item("split", parent: "work-pinned", children: ["s1", "s2"], data: ["splitView": ["layoutOrientation": "horizontal"]]),
            tab("s1", parent: "split", url: "https://left.example/", title: "Left"),
            tab("s2", parent: "split", url: "arc://settings", title: "Arc page"),
            item("work-unpinned", parent: nil, children: ["u1"],
                 data: ["itemContainer": ["containerType": ["spaceItems": ["_0": "space-work"]]]]),
            tab("u1", parent: "work-unpinned", url: "https://today.example/", title: "Today"),
            item("home-pinned", parent: nil, children: ["h1"], data: ["itemContainer": [String: Any]()]),
            tab("h1", parent: "home-pinned", url: "https://home.example/", title: "Home tab"),
            item("home-unpinned", parent: nil, children: ["missing-child"], data: ["itemContainer": [String: Any]()]),
            item("empty-pinned", parent: nil, children: [], data: ["itemContainer": [String: Any]()]),
            item("other-pinned", parent: nil, children: ["o1"], data: ["itemContainer": [String: Any]()]),
            tab("o1", parent: "other-pinned", url: "https://other.example/", title: "Other"),
            item("top-default", parent: nil, children: ["fav1", "fav2"],
                 data: ["itemContainer": ["containerType": ["topApps": ["_0": ["default": true]]]]]),
            tab("fav1", parent: "top-default", url: "https://mail.example/", title: "Mail"),
            tab("fav2", parent: "top-default", url: "https://calendar.example/", title: "Calendar"),
            item("top-other", parent: nil, children: ["fav3"], data: ["itemContainer": [String: Any]()]),
            tab("fav3", parent: "top-other", url: "https://chat.example/", title: "Chat"),
        ]
        let json: [String: Any] = ["version": 1, "sidebar": ["containers": [
            ["global": [String: Any]()],
            ["spaces": flat(spaces), "items": flat(items),
             "topAppsContainerIDs": [["default": true], "top-default", custom, "top-other"]],
        ]]]
        return try jsonData(json)
    }

    @Test func readsSpacesWithPinnedAndUnpinnedTabs() throws {
        let result = try ArcSidebarReader.read(try Self.sidebar(), profileFolder: "Default")
        #expect(result.spaces.map(\.name) == ["Work", "Home"])  // Empty Space dropped, other profile's left out.
        let work = result.spaces[0]
        #expect(work.emoji == "💼")
        #expect(work.tabs.map(\.title) == ["In folder", "Renamed", "Pinned", "Left", "Today"])
        #expect(work.tabs.map(\.isPinned) == [true, true, true, true, false])
        let home = result.spaces[1]
        #expect(home.emoji == nil)  // SF Symbol names aren't emoji.
        #expect(home.tabs.map(\.title) == ["Home tab"])
        #expect(home.tabs[0].isPinned)
    }

    @Test func readsFavoritesPerProfile() throws {
        let result = try ArcSidebarReader.read(try Self.sidebar(), profileFolder: "Default")
        #expect(result.favorites.map(\.title) == ["Mail", "Calendar"])
        #expect(result.favorites.allSatisfy { $0.isFavorite && $0.folder.isEmpty })

        let other = try ArcSidebarReader.read(try Self.sidebar(), profileFolder: "Profile 1")
        #expect(other.spaces.map(\.name) == ["Other profile"])
        #expect(other.spaces[0].emoji == "🎉")
        #expect(other.favorites.map(\.title) == ["Chat"])
    }

    @Test func unknownShapesAreEmptyNotCrashes() throws {
        let empty = try ArcSidebarReader.read(try jsonData(["sidebar": ["containers": [["global": [:]]]]]),
                                              profileFolder: "Default")
        #expect(empty == ArcSidebarReader.Result())
        #expect(throws: (any Error).self) { try ArcSidebarReader.read(Data("{}".utf8), profileFolder: "Default") }
    }

    @Test func survivesCycles() throws {
        let items: [[String: Any]] = [
            Self.item("a", parent: nil, children: ["b"], data: ["list": [:]]),
            Self.item("b", parent: "a", children: ["a"], data: ["list": [:]]),
        ]
        let json: [String: Any] = ["sidebar": ["containers": [[
            "spaces": Self.flat([["id": "s", "title": "S", "containerIDs": ["pinned", "a"]]]),
            "items": Self.flat(items), "topAppsContainerIDs": [Any](),
        ]]]]
        #expect(try ArcSidebarReader.read(try jsonData(json), profileFolder: "Default").spaces.isEmpty)
    }
}
