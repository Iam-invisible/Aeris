import CoreGraphics
import Testing
@testable import BrowserCore

/// `chrome.windows.create({tabId})` (Vimium's "W") arrives with every frame value NaN; AppKit throws on
/// such a frame, which crashed Wisp.
@Suite("Extension window frames")
struct ExtensionWindowFrameTests {
    let current = CGRect(x: 100, y: 80, width: 1200, height: 800)
    let nan = CGFloat.nan

    @Test func nothingAskedForLeavesTheWindowAlone() {
        #expect(ExtensionWindowFrame.resolve(CGRect(x: nan, y: nan, width: nan, height: nan), current: current) == nil)
        #expect(ExtensionWindowFrame.resolve(.null, current: current) == nil)
        #expect(ExtensionWindowFrame.resolve(current, current: current) == nil)
    }

    @Test func missingValuesKeepTheCurrentOnes() {
        let resized = ExtensionWindowFrame.resolve(CGRect(x: nan, y: nan, width: 600, height: nan), current: current)
        #expect(resized == CGRect(x: 100, y: 80, width: 600, height: 800))
        let moved = ExtensionWindowFrame.resolve(CGRect(x: 10, y: 20, width: nan, height: nan), current: current)
        #expect(moved == CGRect(x: 10, y: 20, width: 1200, height: 800))
    }

    @Test func sizeNeverGoesBelowTheMinimum() {
        let tiny = ExtensionWindowFrame.resolve(CGRect(x: 0, y: 0, width: 5, height: -40), current: current)
        #expect(tiny == CGRect(x: 0, y: 0, width: 200, height: 150))
    }

    @Test func infiniteValuesCountAsMissing() {
        let frame = ExtensionWindowFrame.resolve(CGRect(x: CGFloat.infinity, y: 0, width: 640, height: 480), current: current)
        #expect(frame == CGRect(x: 100, y: 0, width: 640, height: 480))
    }
}
