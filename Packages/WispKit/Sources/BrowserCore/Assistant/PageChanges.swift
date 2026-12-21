import Foundation

/// Actual text differences remain inspectable even when the model paraphrases or misses a change.
public struct PageChanges: Sendable {
    public let removed: [String]
    public let added: [String]
    public let truncated: Bool

    public init(before: String, after: String) {
        func lines(_ text: String) -> [String] {
            text.split(whereSeparator: \.isNewline).flatMap { line in
                line.split(separator: ". ").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            }.filter { !$0.isEmpty }
        }
        let old = lines(before), new = lines(after)
        // Bound the worst case for unrelated pages. Preserve order and repeated lines.
        truncated = old.count > 600 || new.count > 600
        let changes = new.prefix(600).difference(from: old.prefix(600))
        removed = changes.removals.compactMap { if case .remove(_, let value, _) = $0 { value } else { nil } }
        added = changes.insertions.compactMap { if case .insert(_, let value, _) = $0 { value } else { nil } }
    }
}
