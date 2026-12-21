import Foundation

/// An explicit one-shot download belongs to its originating Space and cookie store.
public struct DownloadPlan: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let url: URL
    public let when: Date
    public let spaceID: UUID
    public let isolated: Bool

    public init?(url: URL, when: Date, space: Space, now: Date = .now) {
        guard CanvasCard.accepts(url), when > now else { return nil }
        id = UUID()
        self.url = url
        self.when = when
        spaceID = space.id
        isolated = space.isolatesData
    }

    public func ready(in space: Space, unlocked: Bool, now: Date = .now) -> Bool {
        space.id == spaceID && space.isolatesData == isolated && unlocked && now >= when && CanvasCard.accepts(url)
    }
}
