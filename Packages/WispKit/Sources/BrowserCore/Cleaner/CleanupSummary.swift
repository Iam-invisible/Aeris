import Foundation

/// The words at the top of Clean up: a big number and the line under it, before and after cleaning.
///
/// Why here: the cases (nothing picked, sizes unknown, a shorter range, nothing left) are easy to get wrong and easy
/// to test as plain strings, so the view only draws them.
public struct CleanupSummary: Equatable, Sendable {
    public var headline: String
    public var caption: String

    public init(headline: String, caption: String) {
        self.headline = headline
        self.caption = caption
    }

    /// What's ready to clean for the chosen items and range.
    public static func ready(_ estimate: CleanupEstimate, items: Set<CleanupItem>, range: CleanupRange) -> CleanupSummary {
        guard !items.isEmpty else { return CleanupSummary(headline: "Pick something", caption: "Choose what to clean below") }
        guard estimate.hasSomething(in: items) else {
            return CleanupSummary(headline: "All clean", caption: "Nothing to clean right now")
        }
        let span = phrase(for: range)
        if let bytes = estimate.bytes(of: items), bytes > 0 {
            // Sizes are for everything kept; a shorter range clears part of it.
            let caption = range == .allTime ? "Ready to clean" : "At most, \(span)"
            return CleanupSummary(headline: CleanupEstimate.size(bytes), caption: caption)
        }
        return CleanupSummary(headline: "Ready", caption: "\(list(items)), \(span)")
    }

    /// After cleaning: what was freed, or just that it's done when sizes aren't known. `soul`: history was filled
    /// back in with wholesome pages.
    public static func cleaned(freed: Int64?, items: Set<CleanupItem>, soul: Bool = false) -> CleanupSummary {
        var caption = "\(list(items)) cleared"
        if soul, items.contains(.history) { caption += ", and your soul too" }
        if let freed, freed > 0 {
            return CleanupSummary(headline: "Freed \(CleanupEstimate.size(freed))", caption: "All clean. \(caption)")
        }
        return CleanupSummary(headline: "All clean", caption: caption)
    }

    /// The button's words: "Clean 210 MB" when clearing everything of a known size, otherwise "Clean".
    public static func buttonTitle(_ estimate: CleanupEstimate, items: Set<CleanupItem>, range: CleanupRange) -> String {
        if range == .allTime, let bytes = estimate.bytes(of: items), bytes > 0 {
            return "Clean \(CleanupEstimate.size(bytes))"
        }
        return "Clean"
    }

    static func phrase(for range: CleanupRange) -> String {
        switch range {
        case .lastHour: "from the last hour"
        case .today: "from today"
        case .lastWeek: "from the last 7 days"
        case .allTime: "from all time"
        }
    }

    /// "Cache, cookies and history", in the page's order, in sentence case.
    static func list(_ items: Set<CleanupItem>) -> String {
        let names = CleanupItem.allCases.filter(items.contains).enumerated().map { index, item in
            index == 0 ? item.title : item.title.lowercased()
        }
        guard let last = names.last else { return "" }
        return names.count == 1 ? last : names.dropLast().joined(separator: ", ") + " and " + last
    }
}
