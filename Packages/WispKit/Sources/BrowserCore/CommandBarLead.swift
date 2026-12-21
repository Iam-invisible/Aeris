import Foundation

/// What the command bar is about to do, read from what's typed: Wisp's tools ("/"), a bang ("!yt"), a question
/// for the assistant ("?") or an ordinary search or address.
///
/// Why: the bar shows this as a small chip at its trailing edge, so you can see the mode you've switched into
/// before pressing Return. It's worked out from the text alone (no suggestion lists), so it's cheap to ask for
/// on every keystroke.
public enum CommandBarLead: Equatable, Sendable {
    /// Plain text: a search or an address.
    case none
    /// "/" or ">": Wisp's own tools.
    case tools
    /// A known bang: the search goes straight to that site.
    case bang(Bang)
    /// "?question": asks the on-device assistant.
    case ask

    /// - Parameters:
    ///   - bangs: the user's custom bangs, or nil when Bangs is off (then "!w" is plain text).
    ///   - asks: whether a leading "?" asks the assistant (it's on and available).
    public static func lead(for text: String, bangs: [Bang]?, asks: Bool) -> CommandBarLead {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if ToolSearch.isToolQuery(trimmed) { return .tools }
        if asks, trimmed.hasPrefix("?") { return .ask }
        if let bangs, let match = BangParser.match(trimmed, custom: bangs) { return .bang(match.bang) }
        return .none
    }

    /// The chip's words, or nil for plain text.
    public var label: String? {
        switch self {
        case .none: nil
        case .tools: "Tools"
        case .bang(let bang): bang.name
        case .ask: "Ask"
        }
    }
}

/// The lines the empty new-tab bar cycles through in its placeholder, one at a time.
///
/// Why: an empty field that only says "Search" hides most of what the bar can do. Taking turns, the placeholder
/// teaches the shortcuts (/, !, ?) without a help screen, and it only mentions what's turned on.
public enum CommandBarPrompts {
    /// - Parameters:
    ///   - bangs: whether Bangs is on.
    ///   - asks: whether a leading "?" asks the assistant.
    public static func prompts(bangs: Bool, asks: Bool) -> [String] {
        prompts(bangs: bangs, asks: asks, asksInBar: false)
    }

    /// - Parameter asksInBar: "Ask in the bar" is on: the first line says the bar answers questions too.
    public static func prompts(bangs: Bool, asks: Bool, asksInBar: Bool) -> [String] {
        if asksInBar {
            var lines = ["Search or ask anything", "Type / for \(Brand.name)'s tools"]
            if bangs { lines.append("Try !w cats to search Wikipedia") }
            lines.append("Try time in Tokyo or 5 km in miles")
            return lines
        }
        var lines = ["Search or enter an address", "Type / for \(Brand.name)'s tools"]
        if bangs { lines.append("Try !w cats to search Wikipedia") }
        if asks { lines.append("Start with ? to ask the assistant") }
        lines.append("Try time in Tokyo or 5 km in miles")
        return lines
    }

    /// How long each prompt stays, in seconds.
    public static let interval: TimeInterval = 3.6

    /// The prompt to show `elapsed` seconds after the bar opened: the first one, then the next every `interval`.
    public static func prompt(after elapsed: TimeInterval, in prompts: [String], interval: TimeInterval = Self.interval) -> String {
        guard !prompts.isEmpty, interval > 0 else { return prompts.first ?? "" }
        let step = max(0, Int((elapsed / interval).rounded(.down)))
        return prompts[step % prompts.count]
    }
}

/// Rows for "Ask in the bar": an Ask row is always on offer for what's typed, and while an answer is showing in the bar
/// it comes first, as the follow-up.
///
/// Why: with the feature on, the bar is "search or ask", like the Mac's Siri bar. Searching stays the default
/// (Return on plain words still searches), but asking is one arrow key away, and after an answer, Return keeps the
/// conversation going.
public enum AskBarRows {
    /// - Parameters:
    ///   - followingUp: an answer is showing in the bar, so the Ask row goes first.
    ///   - limit: the most rows the bar shows.
    public static func rows(_ rows: [CommandSuggestion], for text: String, followingUp: Bool,
                            limit: Int = 9) -> [CommandSuggestion] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !ToolSearch.isToolQuery(trimmed) else { return rows }
        let question = (trimmed.hasPrefix("?") ? String(trimmed.dropFirst()) : trimmed)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return rows }
        let isAsk: (CommandSuggestion) -> Bool = { if case .ask = $0 { true } else { false } }
        if followingUp {
            return Array(([CommandSuggestion.ask(question: question)] + rows.filter { !isAsk($0) }).prefix(limit))
        }
        // An address isn't a question.
        if rows.contains(where: isAsk) { return rows }
        if case .url = URLInputResolver.resolve(trimmed) { return rows }
        var result = Array(rows.prefix(max(0, limit - 1)))
        result.append(.ask(question: question))
        return result
    }
}
