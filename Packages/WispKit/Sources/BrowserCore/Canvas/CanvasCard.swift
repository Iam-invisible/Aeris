import Foundation

/// One movable object on a Space's canvas. Images are stored separately under the card ID.
public struct CanvasCard: Codable, Identifiable, Equatable, Sendable {
    /// Web cards are interactive on demand. A screenshot never reloads its source.
    public enum Content: Codable, Equatable, Sendable {
        case note(String)
        case website(URL)
        case image
        case movie(URL)
    }

    public let id: UUID
    public var content: Content
    public var title: String
    public var frame: CGRect

    public init(content: Content, title: String, center: CGPoint, id: UUID = UUID()) {
        self.id = id
        self.content = content
        self.title = title
        let size = switch content {
        case .note: CGSize(width: 260, height: 200)
        case .website: CGSize(width: 440, height: 340)
        case .image, .movie: CGSize(width: 360, height: 250)
        }
        frame = CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2,
                       width: size.width, height: size.height)
    }

    public func adjusting(by delta: CGSize, resizing: Bool) -> CGRect {
        if !resizing { return frame.offsetBy(dx: delta.width, dy: delta.height) }
        return CGRect(origin: frame.origin, size: CGSize(width: min(1800, max(220, frame.width + delta.width)),
                                                         height: min(1400, max(150, frame.height + delta.height))))
    }

    public static func accepts(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased()) && url.host()?.isEmpty == false
            && url.user == nil && url.password == nil
    }
}

/// Converts between the window's points and an unbounded plane, keeping the zoom anchor stationary.
public struct CanvasViewport: Codable, Equatable, Sendable {
    public var offset: CGSize = .zero
    public private(set) var zoom: CGFloat = 1

    public init() {}

    public func world(_ point: CGPoint) -> CGPoint {
        CGPoint(x: (point.x - offset.width) / zoom, y: (point.y - offset.height) / zoom)
    }

    public func screen(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x * zoom + offset.width, y: point.y * zoom + offset.height)
    }

    public mutating func setZoom(_ scale: CGFloat, at point: CGPoint) {
        let anchor = world(point)
        zoom = min(2, max(0.1, scale))
        offset = CGSize(width: point.x - anchor.x * zoom, height: point.y - anchor.y * zoom)
    }

    public mutating func fit(_ cards: [CanvasCard], in size: CGSize) {
        let bounds = cards.reduce(CGRect.null) { $0.union($1.frame) }
        guard !bounds.isNull else { self = Self(); return }
        zoom = min(1, max(0.01, min((size.width - 64) / bounds.width, (size.height - 64) / bounds.height)))
        offset = CGSize(width: size.width / 2 - bounds.midX * zoom, height: size.height / 2 - bounds.midY * zoom)
    }
}
