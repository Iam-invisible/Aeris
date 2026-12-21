import CoreGraphics
import Foundation

/// Where the orb sits on the page and where its field and answer go.
///
/// Why: the top corner is also where sites put your account and their buttons, so the orb can be dragged along the
/// top edge. Wherever it ends up, the field and the answer open toward the side with room.
public struct OrbPlacement: Equatable, Sendable {
    public let pageWidth: Double
    /// The orb's spot, from the page's top left.
    public let home: CGPoint
    /// -1: the field and answer open to the left of the orb. 1: to the right.
    public let side: Double
    /// How wide the field and the answer are.
    public let width: Double
    /// The tallest the answer can be.
    public let answerHeight: Double

    /// How close the orb's spot gets to the page's left and right edges.
    public static let margin: Double = 26
    public static let top: Double = 27
    /// The field and the answer reach this far past the orb's spot on its outer side.
    public static let overhang: Double = 22
    /// How far below the orb's spot the answer starts.
    public static let answerTop: Double = 36

    /// - Parameters:
    ///   - inset: how far from the page's right edge the user put it (`BrowserSettings.assistantOrbInset`).
    ///   - drop: extra room at the top while something else is in the corner (the find bar).
    public init(page: CGSize, inset: Double, drop: Double = 0) {
        pageWidth = page.width
        let x = page.width - Self.clamped(inset, pageWidth: page.width)
        home = CGPoint(x: x, y: Self.top + drop)
        side = x >= page.width / 2 ? -1 : 1
        let available = (side < 0 ? x : page.width - x) + Self.overhang - 10
        width = min(max(available, 120), 350)
        answerHeight = min(max(page.height - home.y - Self.answerTop - 16, 120), 420)
    }

    public static func clamped(_ inset: Double, pageWidth: Double) -> Double {
        min(max(inset, margin), max(margin, pageWidth - margin))
    }

    /// The left edge of the field and the answer.
    public var minX: Double { side < 0 ? home.x + Self.overhang - width : home.x - Self.overhang }
}
