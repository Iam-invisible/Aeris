import Foundation
import Testing
@testable import BrowserCore

@Suite("Sidebar width")
struct SidebarWidthTests {
    @Test func staysInRange() {
        #expect(BrowserSettings.clampedSidebarWidth(100) == 240)
        #expect(BrowserSettings.clampedSidebarWidth(900) == 420)
        #expect(BrowserSettings.clampedSidebarWidth(300.4) == 300)
        #expect(BrowserSettings.clampedSidebarWidth(.nan) == BrowserSettings.defaultSidebarWidth)
        #expect(BrowserSettings.clampedSidebarWidth(.infinity) == BrowserSettings.defaultSidebarWidth)
    }

    @Test func draggingFollowsTheSidebarsSide() {
        #expect(BrowserSettings.sidebarWidth(from: 248, dragged: 40, sidebarOnLeft: true) == 288)
        #expect(BrowserSettings.sidebarWidth(from: 300, dragged: 40, sidebarOnLeft: false) == 260)
        #expect(BrowserSettings.sidebarWidth(from: 248, dragged: -400, sidebarOnLeft: true) == 240)
        #expect(BrowserSettings.sidebarWidth(from: 248, dragged: -400, sidebarOnLeft: false) == 420)
    }

    @Test func savedWidthsArePulledIntoRange() throws {
        let wide = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"sidebarWidth": 2000}"#.utf8))
        #expect(wide.sidebarWidth == 420)
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(old.sidebarWidth == 248)
    }
}
