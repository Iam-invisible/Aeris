import CoreGraphics
import Foundation

/// The discreet card: the chat or notes as a small, see-through card floating over the page instead of the panel
/// beside it. Its size, spot and transparency are the user's, remembered for every window.
///
/// The spot is kept from the page's bottom right corner, so the card stays in its corner when the window changes size.
public struct DiscreetCard: Codable, Equatable, Sendable {
    /// Notes and the chat open as the card. Off: in the side panel.
    public var isOn = false
    public var width: Double = 230
    public var height: Double = 170
    public var trailing: Double = 18
    public var bottom: Double = 18
    /// How solid the card's background is while it shows (away from the pointer it's gone altogether). The words fade
    /// more slowly (`contentOpacity`). Starts nearly solid: fainter words tangle with the page's own.
    public var opacity: Double = 0.92

    public static let opacityRange = 0.05...1.0
    public static let minWidth: Double = 150
    public static let minHeight: Double = 90
    public static let maxWidth: Double = 420
    public static let maxHeight: Double = 520
    /// The closest it gets to the page's edges.
    static let margin: Double = 6

    private enum CodingKeys: String, CodingKey {
        case isOn, width, height, trailing, bottom
        // Not "opacity": that was saved when it meant how faint the card got at rest.
        case opacity = "shownOpacity"
    }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = DiscreetCard()
        func number(_ key: CodingKeys, _ fallback: Double) -> Double { (try? c.decodeIfPresent(Double.self, forKey: key)) ?? fallback }
        isOn = (try? c.decodeIfPresent(Bool.self, forKey: .isOn)) ?? d.isOn
        width = number(.width, d.width)
        height = number(.height, d.height)
        trailing = number(.trailing, d.trailing)
        bottom = number(.bottom, d.bottom)
        opacity = number(.opacity, d.opacity)
    }

    public var backgroundOpacity: Double { min(max(opacity, Self.opacityRange.lowerBound), Self.opacityRange.upperBound) }

    public var contentOpacity: Double { 0.45 + 0.55 * backgroundOpacity }

    /// Where it is on a page this big: always all on it, however small the window got.
    public func frame(in page: CGSize) -> CGRect {
        let size = CGSize(width: min(max(width, Self.minWidth), Self.maxWidth, max(page.width - 2 * Self.margin, 1)),
                          height: min(max(height, Self.minHeight), Self.maxHeight, max(page.height - 2 * Self.margin, 1)))
        let x = min(max(page.width - trailing - size.width, Self.margin), max(page.width - size.width - Self.margin, 0))
        let y = min(max(page.height - bottom - size.height, Self.margin), max(page.height - size.height - Self.margin, 0))
        return CGRect(origin: CGPoint(x: x, y: y), size: size)
    }

    /// Dragged by `offset`.
    public func moved(by offset: CGSize, in page: CGSize) -> DiscreetCard {
        let start = frame(in: page)
        var card = self
        card.trailing = page.width - start.maxX - offset.width
        card.bottom = page.height - start.maxY - offset.height
        let end = card.frame(in: page)
        card.trailing = page.width - end.maxX
        card.bottom = page.height - end.maxY
        return card
    }

    /// Its bottom right corner dragged by `offset`; the top left one stays put.
    public func resized(by offset: CGSize, in page: CGSize) -> DiscreetCard {
        let start = frame(in: page)
        var card = self
        card.width = min(max(start.width + offset.width, Self.minWidth), Self.maxWidth, max(page.width - Self.margin - start.minX, Self.minWidth))
        card.height = min(max(start.height + offset.height, Self.minHeight), Self.maxHeight, max(page.height - Self.margin - start.minY, Self.minHeight))
        card.trailing = page.width - start.minX - card.width
        card.bottom = page.height - start.minY - card.height
        return card
    }
}
