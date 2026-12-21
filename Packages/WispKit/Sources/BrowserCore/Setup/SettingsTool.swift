import Foundation

/// A small helper with a switch of its own but no `BrowserFeature`, listed on the Tools page like any tool.
public enum ToolHelper: String, CaseIterable, Sendable {
    case readingPositions, liveText, citations, dueDates, knownIdeas, rewind

    /// Its switch.
    public var isOn: WritableKeyPath<BrowserSettings, Bool> {
        switch self {
        case .readingPositions: \.conveniences.readingPositions
        case .liveText: \.conveniences.liveText
        case .citations: \.conveniences.citations
        case .dueDates: \.conveniences.dueDates
        case .knownIdeas: \.conveniences.knownIdeas
        case .rewind: \.conveniences.rewind
        }
    }
}

/// One row of Settings ▸ Tools: a feature, or a small helper.
///
/// Why one type for both: to the person they're the same thing, a tool with a switch. Which of the two it is in the
/// code used to decide which settings page it was on, and nobody could guess that.
public enum SettingsTool: Hashable, Sendable, Identifiable {
    case feature(BrowserFeature), helper(ToolHelper)

    public var id: String {
        switch self {
        case .feature(let feature): "feature.\(feature.rawValue)"
        case .helper(let helper): "helper.\(helper.rawValue)"
        }
    }

    public var displayName: String {
        switch self {
        case .feature(let feature): feature.displayName
        case .helper(.readingPositions): "Continue where you left off"
        case .helper(.liveText): "Select text in images"
        case .helper(.citations): "Cite this page"
        case .helper(.dueDates): "Find due dates"
        case .helper(.knownIdeas): "Ideas you know"
        case .helper(.rewind): "Rewind"
        }
    }

    public var summary: String {
        switch self {
        case .feature(let feature): feature.summary
        case .helper(.readingPositions): "Come back to a long page and pick up at the same spot."
        case .helper(.liveText): "Copy words out of pictures and paused videos."
        case .helper(.citations): "Make an APA, MLA or Chicago citation from the page's details."
        case .helper(.dueDates): "Find assignments on course pages and add them to your reminders or calendar."
        case .helper(.knownIdeas): "Underline ideas you've met before on any page, and see which ones are new to you."
        case .helper(.rewind): "Slide back to any moment and get your tabs and Spaces as they were."
        }
    }

    public var systemImage: String {
        switch self {
        case .feature(let feature): feature.systemImage
        case .helper(.readingPositions): "bookmark"
        case .helper(.liveText): "text.viewfinder"
        case .helper(.citations): "quote.opening"
        case .helper(.dueDates): "calendar.badge.clock"
        case .helper(.knownIdeas): "lightbulb"
        case .helper(.rewind): "clock.arrow.trianglehead.counterclockwise.rotate.90"
        }
    }
}

public extension ModToolGroup {
    /// The group's rows in Settings ▸ Tools: the store's tools, plus the built-in ones and helpers the store leaves out.
    /// Every feature and helper is in exactly one group, so every switch is on the page once.
    var settingsTools: [SettingsTool] {
        let tools = features.map(SettingsTool.feature)
        return switch self {
        case .everyday: tools + [.feature(.media), .feature(.passwords), .helper(.rewind), .helper(.readingPositions), .helper(.liveText)]
        case .productivity: tools
        case .study: tools + [.helper(.knownIdeas), .helper(.citations), .helper(.dueDates)]
        case .extras: [.feature(.mods)] + tools
        }
    }

    /// The group's heading on the Tools page ("Music & privacy" wouldn't cover Mods).
    var settingsTitle: String { self == .extras ? "Extras" : displayName }
}

public extension BrowserFeature {
    /// The assistant feature that has to be on too, for tools that are nothing without the assistant.
    var neededAssistantTool: AssistantTool? {
        switch self {
        case .quiz: .quizzes
        case .explainSimply: .explainSimply
        default: nil
        }
    }
}

public extension BrowserSettings {
    /// Whether the tool's own switch is on.
    func isOn(_ tool: SettingsTool) -> Bool {
        switch tool {
        case .feature(let feature): isEnabled(feature)
        case .helper(let helper): self[keyPath: helper.isOn]
        }
    }

    /// Flips a tool's switch. Turning one on also turns on what it needs (`BrowserFeature.requirements`).
    mutating func set(_ tool: SettingsTool, on: Bool) {
        switch tool {
        case .feature(let feature):
            if on {
                for needed in feature.requirements { setEnabled(needed, true) }
                if let needed = feature.neededAssistantTool, assistantModes[needed] == .off {
                    assistantModes[needed] = .onRequest
                }
            }
            setEnabled(feature, on)
        case .helper(let helper):
            self[keyPath: helper.isOn] = on
        }
    }

    /// On, but doing nothing because the Assistant (or its part) is off. Quiz me and Explain simply start this way:
    /// they're on from the start and the Assistant isn't.
    func isWaitingForAssistant(_ tool: SettingsTool) -> Bool {
        guard case .feature(let feature) = tool, isEnabled(feature), feature.needsAssistant else { return false }
        return !isEnabled(.assistant) || feature.neededAssistantTool.map { assistantMode($0) == .off } ?? false
    }
}
