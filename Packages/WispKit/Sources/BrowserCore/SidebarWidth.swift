import Foundation

/// How wide the sidebar may be when you drag its edge.
///
/// Why: narrower than the minimum and the address and tab titles stop being readable; wider than the maximum
/// and the page loses too much of the window. A width saved by an older version (or edited by hand) is pulled
/// back into range when settings load.
public extension BrowserSettings {
    static let defaultSidebarWidth: Double = 248
    static let sidebarWidthRange: ClosedRange<Double> = 240...420

    /// `width` kept inside `sidebarWidthRange` and rounded to whole points (so text doesn't land on half
    /// pixels). Anything that isn't a real number gives the default.
    static func clampedSidebarWidth(_ width: Double) -> Double {
        guard width.isFinite else { return defaultSidebarWidth }
        return min(max(width, sidebarWidthRange.lowerBound), sidebarWidthRange.upperBound).rounded()
    }

    /// The width after dragging the sidebar's edge `dragged` points to the right from `start`. On the right
    /// side of the window the edge faces left, so dragging right makes it narrower.
    static func sidebarWidth(from start: Double, dragged: Double, sidebarOnLeft: Bool) -> Double {
        clampedSidebarWidth(sidebarOnLeft ? start + dragged : start - dragged)
    }
}
