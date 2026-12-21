import AppKit
import SwiftUI

/// Wisp's link green: the color of text you can click ("Continue from 40%", "Put back", "Learn more").
///
/// Why: Wisp is black and white, so clickable text tinted with the window's accent looked like plain text in Breeze
/// (and red in a Rose Space). A fresh green says "you can press this" in every Space without fighting the page.
/// Emerald in light mode (dark enough to read on white), a brighter mint-emerald in dark mode.
public extension WispPalette {
    static let link = Color(nsColor: NSColor(name: "WispLink") { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.33, green: 0.85, blue: 0.60, alpha: 1)
            : NSColor(srgbRed: 0.05, green: 0.56, blue: 0.36, alpha: 1)
    })
}
