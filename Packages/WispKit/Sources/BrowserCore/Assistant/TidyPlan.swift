import Foundation

/// One topic group from the tidy-up, named by the model.
public struct TidyGroup: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public var name: String
    public var tabIDs: [UUID]

    public init(name: String, tabIDs: [UUID]) {
        self.name = name
        self.tabIDs = tabIDs
    }
}

/// The tidy-up the model suggested, cleaned up so the app can trust it.
/// Model output can repeat tabs, invent tab numbers or return odd names; this turns it into groups the
/// sidebar can apply directly, with every tab accounted for exactly once.
public struct TidyPlan: Equatable, Sendable {
    public static let otherGroupName = "Other"
    static let maxNameLength = 30

    public var groups: [TidyGroup]
    public var finishedTabIDs: [UUID]
    /// Every tab in the new order (groups flattened, in group order).
    public var order: [UUID]

    public init(groups: [TidyGroup], finishedTabIDs: [UUID], order: [UUID]) {
        self.groups = groups
        self.finishedTabIDs = finishedTabIDs
        self.order = order
    }

    /// Model output uses 1-based tab numbers into `tabIDs`. Rules: out-of-range numbers dropped; each tab in at most one group (first wins); names trimmed, quotes stripped, first letter capitalized, max 30 characters; groups with the same name (case-insensitive) merged; empty groups dropped; tabs in no group collected into a final group named "Other" (only if at least one other group exists; if no groups at all, `groups` is empty and `order` is tabIDs unchanged). finishedTabIDs: valid, unique, in input order.
    ///
    /// A group whose name is empty after cleaning is dropped (its tabs end up in "Other"). If the model made its
    /// own "Other" group, the leftover tabs join it and it moves to the end.
    public static func make(groups: [(name: String, tabNumbers: [Int])], finished: [Int], tabIDs: [UUID]) -> TidyPlan {
        let valid = 1..<(tabIDs.count + 1)
        var assigned = Set<Int>()
        var result: [(name: String, indices: [Int])] = []

        for group in groups {
            let name = cleanedName(group.name)
            guard !name.isEmpty else { continue }
            var indices: [Int] = []
            for number in group.tabNumbers where valid.contains(number) {
                if assigned.insert(number - 1).inserted { indices.append(number - 1) }
            }
            if let existing = result.firstIndex(where: { $0.name.lowercased() == name.lowercased() }) {
                result[existing].indices += indices
            } else {
                result.append((name, indices))
            }
        }
        result.removeAll { $0.indices.isEmpty }

        let finishedIndices = Set(finished.filter { valid.contains($0) }.map { $0 - 1 })
        let finishedIDs = tabIDs.indices.filter(finishedIndices.contains).map { tabIDs[$0] }

        guard !result.isEmpty else {
            return TidyPlan(groups: [], finishedTabIDs: finishedIDs, order: tabIDs)
        }

        let leftovers = tabIDs.indices.filter { !assigned.contains($0) }
        if !leftovers.isEmpty {
            if let other = result.firstIndex(where: { $0.name.lowercased() == otherGroupName.lowercased() }) {
                var group = result.remove(at: other)
                group.indices += leftovers
                result.append(group)
            } else {
                result.append((otherGroupName, leftovers))
            }
        }

        let tidyGroups = result.map { TidyGroup(name: $0.name, tabIDs: $0.indices.map { tabIDs[$0] }) }
        return TidyPlan(groups: tidyGroups, finishedTabIDs: finishedIDs, order: tidyGroups.flatMap(\.tabIDs))
    }

    /// Trimmed, without surrounding quotes, first letter capitalized, at most 30 characters (cut at a word
    /// boundary when possible).
    static func cleanedName(_ raw: String) -> String {
        let quotes = CharacterSet(charactersIn: "\"'“”‘’«»`")
        var name = raw.split(whereSeparator: \.isNewline).joined(separator: " ")
            .trimmingCharacters(in: .whitespaces.union(quotes))
        name = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if name.count > maxNameLength {
            let window = name.prefix(maxNameLength)
            if let space = window.lastIndex(of: " "), space > window.startIndex {
                name = String(window[..<space])
            } else {
                name = String(window)
            }
            name = name.trimmingCharacters(in: .whitespaces.union(quotes).union(.punctuationCharacters))
        }
        guard let first = name.first else { return "" }
        return first.uppercased() + name.dropFirst()
    }
}
