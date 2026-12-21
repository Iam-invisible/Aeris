import Foundation

/// How long a finished download stays in the downloads list. The file itself is never touched.
public enum DownloadsRetention: String, Codable, CaseIterable, Sendable, Identifiable {
    case untilQuit, oneDay, oneWeek, oneMonth, forever

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .untilQuit: "When \(Brand.name) quits"
        case .oneDay: "After a day"
        case .oneWeek: "After a week"
        case .oneMonth: "After a month"
        case .forever: "Never"
        }
    }

    /// Nil for `untilQuit` (nothing is kept) and `forever` (nothing expires).
    public var maxAge: TimeInterval? {
        switch self {
        case .untilQuit, .forever: nil
        case .oneDay: 86_400
        case .oneWeek: 7 * 86_400
        case .oneMonth: 30 * 86_400
        }
    }
}
