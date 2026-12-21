import AppKit
import SwiftUI
import Testing
@testable import DesignSystem

/// Wisp's hover hints hug their text: a one-word hint like "Pause" isn't a wide bar, and a long one wraps.
@MainActor
@Suite("Tooltip size")
struct TooltipSizeTests {
    private func size(_ text: String) -> CGSize {
        let bubble = WispTooltipBubble(text: text, anchor: .zero, bounds: CGSize(width: 1200, height: 800))
        return NSHostingController(rootView: bubble).sizeThatFits(in: CGSize(width: 1200, height: 800))
    }

    @Test func shortHintsAreNarrow() {
        let pause = size("Pause")
        #expect(pause.width < 80)
        #expect(pause.width > 20)
    }

    @Test func longHintsWrapAtTheCap() {
        let long = size(String(repeating: "Opens Spotify's web player beside the page. ", count: 3))
        #expect(long.width <= 260 + 16 + 1)
        #expect(long.height > size("Pause").height)
    }
}
