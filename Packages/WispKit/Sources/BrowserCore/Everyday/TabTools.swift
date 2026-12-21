import Foundation

/// An optional, user-chosen mark that survives sleeping, reopening and moving a tab.
public struct TabMark: Codable, Equatable, Sendable {
    public var icon: String
    public var color: String
    public init(icon: String = "", color: String = "") {
        self.icon = String(icon.prefix(1))
        self.color = color
    }
    public static let colors = ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Pink"]
}

#if !STOCK_WISP
/// Explicit sorting preserves the pinned section, folder membership and split partners.
public enum TabSort: String, CaseIterable, Sendable {
    case domain = "Domain", oldest = "Oldest first", newest = "Newest first", memory = "Most memory"
}

extension TabStore {
    public func sortTabs(_ order: TabSort, bytes: [UUID: UInt64] = [:]) {
        let sorted = regularTabs.sorted { a, b in
            switch order {
            case .domain:
                (a.displayHost ?? "\u{ffff}").localizedStandardCompare(b.displayHost ?? "\u{ffff}") == .orderedAscending
            case .oldest: a.openedAt < b.openedAt
            case .newest: a.openedAt > b.openedAt
            case .memory: bytes[a.id, default: 0] > bytes[b.id, default: 0]
            }
        }
        arrange(regular: sorted.map(\.id))
    }

    /// Exact address, including fragment and query. Keep visible and pinned copies first.
    public func duplicateCandidates() -> [UUID] {
        let protected = Set(splits.flatMap { [$0.left, $0.right] } + pinnedTabs.map(\.id) + [selectedID].compactMap { $0 })
        var seen = Set(tabs.filter { protected.contains($0.id) }.compactMap { $0.url?.absoluteString })
        return regularTabs.compactMap { tab in
            guard let url = tab.url, CanvasCard.accepts(url), !protected.contains(tab.id),
                  !seen.insert(url.absoluteString).inserted, !tab.isLoading, !tab.isAudible else { return nil }
            return tab.id
        }
    }

    public func formattedLinks(_ ids: [UUID], clean: Bool, markdown: Bool) -> String {
        let wanted = Set(ids)
        return orderedTabs.compactMap { tab -> String? in
            guard wanted.contains(tab.id), var url = tab.url else { return nil }
            if clean { url = LinkCleaner.clean(url) ?? url }
            var title = tab.displayTitle.components(separatedBy: .newlines).joined(separator: " ")
            if markdown {
                for c in ["\\", "[", "]"] { title = title.replacingOccurrences(of: c, with: "\\" + c) }
                return "- [\(title)](<\(url.absoluteString)>)"
            }
            return "• \(title) — \(url.absoluteString)"
        }.joined(separator: "\n")
    }
}

/// Arithmetic stays on the device. History only contains explicitly accepted results.
public struct Calculation: Identifiable, Equatable, Sendable {
    public var id: String { expression }
    public let expression: String
    public let answer: String

    public init?(_ input: String) {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 256, !text.lowercased().replacingOccurrences(of: "exp(", with: "(").contains("x"), !text.contains("="),
              let expression = try? StudyExpression(text), let number = expression.value(at: 0) else { return nil }
        self.expression = text
        answer = String(format: "%.14g", number == 0 ? 0 : number)
    }

    public func remembering(in history: [Calculation]) -> [Calculation] {
        [self] + history.filter { $0.id != id }.prefix(49)
    }
}

extension WindowSnapshot {
    /// Preserve the layout and safe navigation state without retaining submitted or typed forms.
    public func forReopening() -> WindowSnapshot {
        var remaining = 8 * 1024 * 1024
        return mappingTabs { saved in
            var copy = saved
            if let state = saved.interactionState, state.count <= remaining {
                remaining -= state.count
                copy.interactionState = SavedPageState.cleaned(state)
            } else {
                copy.interactionState = nil
            }
            return copy
        }
    }
}
#endif
