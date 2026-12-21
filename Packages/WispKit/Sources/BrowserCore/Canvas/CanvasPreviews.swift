import Foundation

/// Tracks previews for one open Canvas window. Each website keeps its own state, even at the same URL.
public struct CanvasPreviews: Equatable, Sendable {
    private var websites: Set<UUID> = []
    private var movie: UUID?

    public init() {}

    public var count: Int { websites.count + (movie == nil ? 0 : 1) }

    public func contains(_ id: UUID) -> Bool {
        websites.contains(id) || movie == id
    }

    public mutating func start(_ card: CanvasCard) {
        switch card.content {
        case .website: websites.insert(card.id)
        case .movie: movie = card.id
        case .image, .note: break
        }
    }

    public mutating func stop(_ id: UUID) {
        websites.remove(id)
        if movie == id { movie = nil }
    }
}
