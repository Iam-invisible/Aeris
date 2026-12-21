import Foundation

/// How well you remembered a card, from the four buttons under it.
public enum ReviewGrade: String, Codable, CaseIterable, Sendable, Identifiable {
    case again, hard, good, easy

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .again: "Again"
        case .hard: "Hard"
        case .good: "Good"
        case .easy: "Easy"
        }
    }

    /// SM-2's 0–5 answer quality.
    var quality: Int {
        switch self {
        case .again: 1
        case .hard: 3
        case .good: 4
        case .easy: 5
        }
    }
}

/// When a card comes back, in the spirit of SuperMemo's SM-2: each time you remember it, the gap grows by
/// the card's ease (2.5 to start); forgetting it starts the gaps over and makes the card a little harder.
///
/// Why SM-2 and not something newer (FSRS): it's a few lines, needs no history or fitted weights, and is
/// what most students know from Anki. Stored as plain values so a deck file is readable and portable.
public struct CardSchedule: Codable, Equatable, Sendable {
    /// SM-2's E-factor: how fast the gaps grow. Never below `minimumEase`.
    public var ease: Double
    /// The last gap, in days (0 while the card is new or was just forgotten).
    public var intervalDays: Int
    /// Reviews remembered in a row.
    public var repetitions: Int
    /// Times the card was forgotten after being learned.
    public var lapses: Int
    /// When the card is next shown. A new card is due at once.
    public var due: Date
    public var lastReviewed: Date?

    public static let startingEase = 2.5
    public static let minimumEase = 1.3
    /// No gap grows past a year.
    public static let maximumIntervalDays = 365
    /// A forgotten card comes back within the same sitting.
    public static let relearnDelay: TimeInterval = 10 * 60
    /// "Hard" on a card seen for the first time: back later today, still new (so it differs from "Good", 1 day).
    public static let hardFirstDelay: TimeInterval = 60 * 60

    public init(due: Date) {
        ease = Self.startingEase
        intervalDays = 0
        repetitions = 0
        lapses = 0
        self.due = due
        lastReviewed = nil
    }

    public var isNew: Bool { lastReviewed == nil }

    public func isDue(at date: Date) -> Bool { due <= date }

    /// The schedule after answering `grade` at `date`.
    public func reviewed(_ grade: ReviewGrade, at date: Date, calendar: Calendar = .current) -> CardSchedule {
        var next = self
        next.lastReviewed = date
        guard grade != .again else {
            if repetitions > 0 { next.lapses += 1 }
            next.repetitions = 0
            next.intervalDays = 0
            next.ease = max(Self.minimumEase, ease - 0.2)
            next.due = date.addingTimeInterval(Self.relearnDelay)
            return next
        }
        let q = Double(grade.quality)
        next.ease = max(Self.minimumEase, ease + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02)))
        if repetitions == 0, grade == .hard {
            next.due = date.addingTimeInterval(Self.hardFirstDelay)
            return next
        }
        let days: Double = switch repetitions {
        case 0: grade == .easy ? 4 : 1
        case 1: grade == .hard ? 3 : (grade == .easy ? 8 : 6)
        default:
            switch grade {
            case .hard: Double(max(intervalDays, 1)) * 1.2
            case .easy: Double(max(intervalDays, 1)) * next.ease * 1.3
            default: Double(max(intervalDays, 1)) * next.ease
            }
        }
        // Always at least a day longer than before, so "Good" never shows a card sooner than last time.
        let rounded = Int(days.rounded())
        next.intervalDays = min(Self.maximumIntervalDays, repetitions >= 2 ? max(rounded, intervalDays + 1) : max(rounded, 1))
        next.repetitions += 1
        next.due = calendar.date(byAdding: .day, value: next.intervalDays, to: date) ?? date.addingTimeInterval(Double(next.intervalDays) * 86_400)
        return next
    }

    /// "10 min", "1 day", "6 days", "3 mo": what a grade button would do, shown under it.
    public func preview(_ grade: ReviewGrade, at date: Date, calendar: Calendar = .current) -> String {
        let next = reviewed(grade, at: date, calendar: calendar)
        return Self.gapText(next.due.timeIntervalSince(date))
    }

    /// A short gap: "10 min", "1 day", "12 days", "2 mo", "1 yr".
    public static func gapText(_ seconds: TimeInterval) -> String {
        let minutes = Int((seconds / 60).rounded())
        if minutes < 60 { return "\(max(1, minutes)) min" }
        let days = Int((seconds / 86_400).rounded())
        if days < 1 { return "\(Int((seconds / 3_600).rounded())) h" }
        if days == 1 { return "1 day" }
        if days < 31 { return "\(days) days" }
        if days < 365 { return "\(Int((Double(days) / 30.4).rounded())) mo" }
        return "\(max(1, Int((Double(days) / 365).rounded()))) yr"
    }
}
