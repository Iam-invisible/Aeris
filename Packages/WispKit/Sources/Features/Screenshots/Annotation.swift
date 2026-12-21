import CoreGraphics
import Foundation

/// One mark on a capture. Geometry is in the image's own pixels with a top-left origin, so the export is
/// full resolution whatever size the editor window was.
public struct Annotation: Equatable, Sendable, Identifiable {
    /// What was drawn.
    public enum Shape: Equatable, Sendable {
        /// A freehand line through the points.
        case pen([CGPoint])
        /// A wide, see-through freehand line.
        case highlighter([CGPoint])
        /// A line with a head at `end`.
        case arrow(start: CGPoint, end: CGPoint)
        case rectangle(CGRect)
        /// Text whose top-left corner is at `origin`.
        case text(String, origin: CGPoint)
    }

    public var id: UUID
    public var shape: Shape
    public var color: AnnotationColor
    /// Line width in image pixels; for text, the font size in image pixels.
    public var size: CGFloat

    public init(id: UUID = UUID(), shape: Shape, color: AnnotationColor, size: CGFloat) {
        self.id = id
        self.shape = shape
        self.color = color
        self.size = size
    }

    /// Opacity the mark is drawn with.
    var alpha: Double {
        if case .highlighter = shape { return 0.4 }
        return 1
    }

    /// False for marks too small to keep (a click with the arrow or rectangle tool, empty text).
    public var isMeaningful: Bool {
        switch shape {
        case .pen(let points), .highlighter(let points):
            return !points.isEmpty
        case .arrow(let start, let end):
            return hypot(end.x - start.x, end.y - start.y) >= 3
        case .rectangle(let rect):
            return rect.standardized.width >= 3 && rect.standardized.height >= 3
        case .text(let string, _):
            return !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// Adds a point to a pen or highlighter stroke; other shapes are unchanged.
    public mutating func append(_ point: CGPoint) {
        switch shape {
        case .pen(let points): shape = .pen(points + [point])
        case .highlighter(let points): shape = .highlighter(points + [point])
        default: break
        }
    }
}
