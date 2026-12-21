import Foundation

/// Whether a tool can run right now, and if not, what's in the way.
///
/// Why: tools that were off used to vanish from search and the menus, so nobody could tell "switched off" from
/// "doesn't exist". With a status, search can list every tool and offer to turn it on right there.
public enum ToolStatus: Int, Equatable, Sendable {
    /// Runs when picked.
    case ready
    /// Switched off in Settings; picking it turns it on.
    case off
    /// It's on, but needs a web page in front.
    case needsPage
}

/// A tool found by search, with what picking it will do.
public struct ToolRow: Equatable, Sendable {
    public var tool: WispTool
    public var status: ToolStatus

    public init(_ tool: WispTool, _ status: ToolStatus) {
        self.tool = tool
        self.status = status
    }
}

public extension WispTool {
    /// The assistant feature whose own mode (Off, When I ask, Automatically) also has to be on.
    var assistantTool: AssistantTool? {
        switch self {
        case .summarize: .pageSummaries
        case .compareTabs: .compareTabs
        case .tidyTabs: .tidyTabs
        case .quizMe, .reviewCards: .quizzes
        default: nil
        }
    }

    /// The small helper switch (Settings ▸ Tools) the tool runs on.
    var helperSwitch: WritableKeyPath<ConvenienceSettings, Bool>? {
        switch self {
        case .citePage: \.citations
        case .dueDates: \.dueDates
        case .newIdeas: \.knownIdeas
        case .rewind: \.rewind
        case .highlights: \.highlights
        default: nil
        }
    }

    /// Tools that keep something (notes, cards, boosts, web apps), so private windows don't have them.
    var worksInPrivateWindows: Bool {
        switch self {
        case .quizMe, .reviewCards, .lectureNotes, .newIdeas, .rewind, .notes, .discreetNotes, .highlights, .boosts, .calmPresets,
             .webApp: false
        default: true
        }
    }
}

public extension BrowserSettings {
    /// Whether every switch the tool depends on is on: its feature, the Assistant, its assistant mode, its helper.
    func isOn(_ tool: WispTool) -> Bool {
        tool.requiredFeatures.allSatisfy(isEnabled)
            && tool.assistantTool.map { assistantMode($0) != .off } ?? true
            && tool.helperSwitch.map { conveniences[keyPath: $0] } ?? true
    }

    /// Turns on every switch the tool depends on, and nothing else. Switches already on keep their options.
    mutating func turnOn(_ tool: WispTool) {
        for feature in tool.requiredFeatures { setEnabled(feature, true) }
        if let assistantTool = tool.assistantTool, assistantModes[assistantTool] == .off {
            assistantModes[assistantTool] = .onRequest
        }
        if let helper = tool.helperSwitch { conveniences[keyPath: helper] = true }
    }

    /// The "Dark pages" switch in the Tools menu. Turning it on also turns on dark mode's feature, so the switch
    /// never shows on while pages stay bright.
    var darkPagesOn: Bool {
        get { isEnabled(.darkMode) && darkPages != .off }
        set {
            if newValue { setEnabled(.darkMode, true) }
            darkPages = newValue ? .always : .off
        }
    }
}

public extension ToolSearch {
    /// The command bar's tool rows for `input`.
    ///
    /// "/" lists every tool by category, ready ones first in each, with the tools waiting for a page after all of them
    /// (on the start page they'd fill the first screen with rows you can't pick). "/words" lists every match. Plain words
    /// add at most two rows, and only one of them may be a tool that can't run yet: it has to match by name or
    /// keyword (not by scattered letters) with three letters or more, so ordinary searches aren't full of offers.
    /// - Parameter status: what's in a tool's way, or nil to leave the tool out.
    static func rows(_ input: String, in tools: [WispTool], status: (WispTool) -> ToolStatus?) -> [ToolRow] {
        var found: [WispTool: ToolStatus] = [:]
        for tool in tools { found[tool] = status(tool) }
        // Ready tools first (a stable sort), so they win ties.
        let ranked = tools.enumerated()
            .compactMap { index, tool in found[tool].map { (tool: tool, rank: $0.rawValue, index: index) } }
            .sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }
            .map(\.tool)
        let row: (WispTool) -> ToolRow? = { tool in found[tool].map { ToolRow(tool, $0) } }

        if let query = toolQuery(input) {
            guard query.isEmpty else { return matches(input, in: ranked, limit: ranked.count).compactMap(row) }
            // The categories keep the order `tools` has them in (a place's own first).
            var order: [WispToolCategory] = []
            for tool in tools where !order.contains(tool.category) { order.append(tool.category) }
            return (byCategory(ranked.filter { found[$0] != .needsPage }, order: order)
                + byCategory(ranked.filter { found[$0] == .needsPage }, order: order)).compactMap(row)
        }
        let query = normalized(input)
        var waiting = 0
        return matches(input, in: ranked, limit: ranked.count).filter { tool in
            guard found[tool] != .ready else { return true }
            guard waiting == 0, query.count >= 3, let score = score(query, tool, shortQuery: false),
                  score >= 500 else { return false }
            waiting += 1
            return true
        }.prefix(2).compactMap(row)
    }
}
