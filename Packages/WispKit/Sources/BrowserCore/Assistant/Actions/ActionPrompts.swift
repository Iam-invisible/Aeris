import Foundation

extension AssistantPrompts {
    /// Instructions for planning browser actions: what the tools are for, then the tabs and Spaces. Kept short,
    /// because the tools' descriptions and the tab list share the on-device model's small context.
    /// Characters of the chat so far given to the planner, for "close them" or "pin that one".
    public static let actionRecapBudget = 700

    public static func actionInstructions(for context: ActionContext, conversation: String = "") -> String {
        var lines = [
            "You control a web browser for the user by calling tools. Call the tools needed to do what the user asks, in order, then reply in one short sentence saying what you planned.",
            "Nothing happens until the user approves. Plan everything they asked for, and nothing they didn't ask for.",
            "Pick tabs by the site or words the user said, like youtube. Use tab numbers only when the user gives them. For “these tabs”, use these.",
            "If a tool says it can't do something, tell the user briefly. Never make up tabs, Spaces or web addresses.",
        ]
        if context.allowsTabActions {
            lines.append("")
            if let space = context.currentSpace { lines.append("Current Space: \(singleLine(space.name))") }
            let others = context.spaces.filter { $0.id != context.currentSpaceID }.map { singleLine($0.name) }
            if !others.isEmpty { lines.append("Other Spaces: \(others.joined(separator: ", "))") }
            lines.append("Open tabs:")
            lines.append(contentsOf: tabLines(context.tabs))
        }
        if context.pageControls != nil, let tab = context.selectedTab {
            lines.append("")
            lines.append("The current page is “\(singleLine(String(tab.title.prefix(80))))”. To act on it, name the button, link, field or section as it appears on the page.")
        }
        if !conversation.isEmpty {
            lines.append("")
            lines.append("Earlier in this chat, for words like “them” or “that one”:")
            lines.append(conversation)
        }
        return lines.joined(separator: "\n")
    }

    /// "3. Title — host (current, pinned)", one per tab.
    static func tabLines(_ tabs: [ActionContext.Tab]) -> [String] {
        guard !tabs.isEmpty else { return ["(none)"] }
        return tabs.enumerated().map { offset, tab in
            let title = singleLine(String(tab.title.prefix(70)))
            var line = "\(offset + 1). \(title.isEmpty ? "Untitled" : title)"
            if !tab.host.isEmpty { line += " — \(tab.host)" }
            var marks: [String] = []
            if tab.isSelected { marks.append("current") }
            if tab.isPicked { marks.append("picked") }
            if tab.isPinned { marks.append("pinned") }
            if tab.isMuted { marks.append("muted") }
            if !marks.isEmpty { line += " (\(marks.joined(separator: ", ")))" }
            return line
        }
    }
}
