import Foundation

/// How one assistant feature behaves: not at all, only when you ask (a menu item, a button, a typed "?"), or
/// on its own. Each feature picks its own, under the Assistant switch in Settings ▸ Tools.
public enum AssistantMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case off
    case onRequest
    case automatic

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .off: "Off"
        case .onRequest: "When I ask"
        case .automatic: "Automatically"
        }
    }
}

/// The assistant's features, each with its own `AssistantMode`. They exist so someone can, say, have tabs
/// named automatically while summaries only happen when asked, or turn one feature off entirely.
public enum AssistantTool: String, Codable, CaseIterable, Sendable, Identifiable {
    case tabNames
    case downloadNames
    case pageSummaries
    case pageQuestions
    case commandBarQuestions
    case tidyTabs
    case compareTabs
    case tabActions
    case pageActions
    case quizzes
    case explainSimply
    case memory

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .tabNames: "Tab names"
        case .downloadNames: "Download names"
        case .pageSummaries: "Page summaries"
        case .pageQuestions: "Questions about a page"
        case .commandBarQuestions: "Questions in the command bar"
        case .tidyTabs: "Tidy tabs"
        case .compareTabs: "Compare tabs"
        case .tabActions: "Tab and Space actions"
        case .pageActions: "Actions on pages"
        case .quizzes: "Quizzes and flashcards"
        case .explainSimply: "Explain simply"
        case .memory: "Memory about you"
        }
    }

    public var icon: String {
        switch self {
        case .tabNames: "character.cursor.ibeam"
        case .downloadNames: "arrow.down.doc"
        case .pageSummaries: "text.append"
        case .pageQuestions: "bubble.left.and.text.bubble.right"
        case .commandBarQuestions: "magnifyingglass"
        case .tidyTabs: "square.stack.3d.up"
        case .compareTabs: "tablecells"
        case .tabActions: "rectangle.stack"
        case .pageActions: "cursorarrow.click"
        case .quizzes: "rectangle.on.rectangle.angled"
        case .explainSimply: "text.bubble"
        case .memory: "person.text.rectangle"
        }
    }

    /// The modes that mean something for this feature. A chat about a page only ever starts when you ask.
    public var supportedModes: [AssistantMode] {
        switch self {
        case .pageQuestions, .compareTabs, .quizzes, .explainSimply: [.off, .onRequest]
        default: AssistantMode.allCases
        }
    }

    /// The mode before the user picks one: everything waits to be asked, except the command bar's Ask row,
    /// which only appears when what you typed reads like a question.
    public var defaultMode: AssistantMode {
        switch self {
        case .commandBarQuestions: .automatic
        // Keeping anything about someone between chats is their choice to make.
        case .memory: .off
        default: .onRequest
        }
    }

    /// What the feature does in `mode`, for the line under its picker in Settings.
    public func explanation(for mode: AssistantMode) -> String {
        switch (self, mode) {
        case (.memory, .off): "Each chat still remembers what was said in it. Nothing is kept after it ends."
        case (_, .off): "Turned off."
        case (.tabNames, .onRequest): "Right-click a tab and choose Rename with Assistant."
        case (.tabNames, .automatic): "Tabs with long titles get a short name once the page loads. Hover to see the full title."
        case (.downloadNames, .onRequest): "Click the sparkles next to a download with a name like 3f9a7c21.pdf."
        case (.downloadNames, .automatic): "Downloads with names like 3f9a7c21.pdf are renamed when they finish. Undo is in the downloads list."
        case (.pageSummaries, .onRequest): "Choose View ▸ Summarize Page."
        case (.pageSummaries, .automatic): "Articles you open in Reader start with a short summary. View ▸ Summarize Page works too."
        case (.pageQuestions, _): "Choose View ▸ Show Assistant and ask about the page you're on."
        case (.commandBarQuestions, .onRequest): "Start with ? in the command bar, like ?how do bridges work."
        case (.commandBarQuestions, .automatic): "An Ask row appears when what you type reads like a question. Starting with ? works too."
        case (.tidyTabs, .onRequest): "Choose Spaces ▸ Tidy Tabs."
        case (.tidyTabs, .automatic): "When a Space gets crowded, you're offered to tidy it. Nothing moves until you say so."
        case (.compareTabs, _): "Choose Spaces ▸ Compare Tabs for a table, or Ask across tabs for research with up to six sources. Type ?/ in ⌘T for workflows."
        case (.tabActions, .onRequest): "Ask in the assistant, like “close all YouTube tabs”. You see the plan and choose Run."
        case (.tabActions, .automatic): "Ask in the assistant and it happens right away, with Undo. Anything risky still asks first."
        case (.pageActions, .onRequest): "Ask in the assistant, like “scroll to the reviews”. You see the plan and choose Run."
        case (.pageActions, .automatic): "Clicks, typing and scrolling happen right away. Submitting, buying, sending or deleting always asks first."
        case (.quizzes, _): "Choose View ▸ Quiz Me on This Page. Needs Quiz me, under Study."
        case (.explainSimply, _): "Select text, right-click it and choose Explain Simply. Needs Explain simply, under Study."
        case (.memory, .onRequest): "Say “remember that I'm learning Spanish” and later chats know it. Only what you ask it to remember is kept."
        case (.memory, .automatic): "The assistant also keeps useful things you tell it, like what you study, to give better answers. Never health, money or beliefs."
        }
    }
}

/// The mode picked for each assistant feature. Stored as names, so a feature a newer build added, or a
/// mode one feature doesn't support, falls back to the default instead of breaking the settings.
public struct AssistantModes: Codable, Equatable, Sendable {
    private var picked: [AssistantTool: AssistantMode] = [:]

    public init() {}

    public subscript(tool: AssistantTool) -> AssistantMode {
        get {
            guard let mode = picked[tool], tool.supportedModes.contains(mode) else { return tool.defaultMode }
            return mode
        }
        set {
            picked[tool] = tool.supportedModes.contains(newValue) ? newValue : tool.defaultMode
        }
    }

    public init(from decoder: Decoder) throws {
        let names = try decoder.singleValueContainer().decode([String: String].self)
        for (tool, mode) in names {
            guard let tool = AssistantTool(rawValue: tool), let mode = AssistantMode(rawValue: mode),
                  tool.supportedModes.contains(mode) else { continue }
            picked[tool] = mode
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(Dictionary(uniqueKeysWithValues: picked.map { ($0.key.rawValue, $0.value.rawValue) }))
    }
}
