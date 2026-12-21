import Foundation
import Testing
@testable import WebEngine

/// Reading what the page-menu script sends (right-clicks and drop-downs) into Wisp's requests.
@MainActor
@Suite("Page menus")
struct PageMenuScriptTests {
    @Test func rightClickOnALinkInsideSelectedText() throws {
        let body: [String: Any] = ["kind": "context", "link": "https://example.com/a", "linkText": "A page",
                                   "image": NSNull(), "selection": "some words"]
        let parsed = PageMenuScript.request(from: body, isMainFrame: true)
        let request = try #require(parsed)
        guard case .context(let link, let text, let image, let selection) = request else {
            Issue.record("Expected a right-click request")
            return
        }
        #expect(link == URL(string: "https://example.com/a"))
        #expect(text == "A page")
        #expect(image == nil)
        #expect(selection == "some words")
    }

    @Test func scriptLinksAndEmptySelectionAreDropped() throws {
        let body: [String: Any] = ["kind": "context", "link": "javascript:alert(1)", "selection": "",
                                   "image": "https://example.com/i.png"]
        let parsed = PageMenuScript.request(from: body, isMainFrame: false)
        let request = try #require(parsed)
        guard case .context(let link, _, let image, let selection) = request else {
            Issue.record("Expected a right-click request")
            return
        }
        #expect(link == nil)
        #expect(selection == nil)
        #expect(image == URL(string: "https://example.com/i.png"))
    }

    @Test func dropDownKeepsGroupsDisabledOptionsAndMainFrameRect() throws {
        let body: [String: Any] = [
            "kind": "select", "selected": 1, "rect": [10.0, 20.0, 120.0, 24.0],
            "options": [
                ["label": "Pick one", "group": NSNull(), "disabled": true],
                ["label": "Apple", "group": "Fruit", "disabled": false],
                ["label": "Pear", "group": "Fruit", "disabled": false],
            ],
        ]
        let parsed = PageMenuScript.request(from: body, isMainFrame: true)
        let request = try #require(parsed)
        guard case .select(let options, let selected, let rect) = request else {
            Issue.record("Expected a drop-down request")
            return
        }
        #expect(options.map(\.label) == ["Pick one", "Apple", "Pear"])
        #expect(options.map(\.group) == [nil, "Fruit", "Fruit"])
        #expect(options.map(\.isEnabled) == [false, true, true])
        #expect(selected == 1)
        #expect(rect == CGRect(x: 10, y: 20, width: 120, height: 24))

        // In an iframe the rectangle is relative to the frame, so it's left out.
        let inFrame = PageMenuScript.request(from: body, isMainFrame: false)
        guard case .select(_, _, let frameRect) = try #require(inFrame) else {
            Issue.record("Expected a drop-down request")
            return
        }
        #expect(frameRect == nil)
    }

    @Test func unknownMessagesAreIgnored() {
        #expect(PageMenuScript.request(from: ["kind": "other"], isMainFrame: true) == nil)
        #expect(PageMenuScript.request(from: ["kind": "select"], isMainFrame: true) == nil)
    }
}
