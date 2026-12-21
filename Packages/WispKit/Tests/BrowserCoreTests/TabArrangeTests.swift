import Foundation
import Testing
@testable import BrowserCore

@Suite("Tidy tabs order")
@MainActor
struct TabArrangeTests {
    @Test func arrangesRegularTabsAndKeepsPinnedFirst() {
        let store = TabStore()
        let tabs = ["a", "b", "c", "d"].map { BrowserTab(url: URL(string: "https://\($0).com"), title: $0) }
        tabs.forEach { store.add($0) }
        store.setPinned(tabs[0].id, true)
        // "b" isn't listed, so it goes after the listed ones; an unknown id is ignored.
        store.arrange(regular: [tabs[3].id, UUID(), tabs[2].id])
        #expect(store.orderedTabs.map(\.title) == ["a", "d", "c", "b"])
    }
}
