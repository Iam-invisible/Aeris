import Foundation

/// What a Space is for: studying, building software, or everything else. Wisp shifts with it.
///
/// Why: the user asked for a student mode and a dev mode that change with what you're doing. Tying the mode to a
/// Space (instead of one global switch) means switching Spaces switches mode on its own: the Bio Space looks and
/// acts like a notebook, the side-project Space like a workbench. A place only changes what comes first (the
/// paper behind the page, the start page, which tools are suggested, the command bar's order, the copy); every
/// tool stays reachable in every place. See DECISIONS.md "Places".
public enum SpacePlace: String, Codable, CaseIterable, Sendable, Identifiable {
    case study, dev, everyday

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .study: "Study"
        case .dev: "Dev"
        case .everyday: "Everyday"
        }
    }

    /// One line under the title in the place picker.
    public var blurb: String {
        switch self {
        case .study: "Lectures, readings, flashcards, focus."
        case .dev: "Localhost, docs, repos, the inspector."
        case .everyday: "Shopping, music, the rest of life."
        }
    }

    /// The icon a new Space of this kind starts with.
    public var defaultIcon: String {
        switch self {
        case .study: "wisp.study"
        case .dev: "wisp.code"
        case .everyday: "wisp.home"
        }
    }

#if !STOCK_WISP
    /// The order the command bar lists tool groups in for this place: its own tools first.
    public var categoryOrder: [WispToolCategory] {
        switch self {
        case .study: [.study, .focus, .page, .tabs, .media, .privacy, .dev, .browser]
        case .dev: [.dev, .page, .tabs, .focus, .study, .privacy, .media, .browser]
        case .everyday: [.page, .tabs, .media, .focus, .study, .privacy, .dev, .browser]
        }
    }

    /// Tools this place puts first when two matches score the same.
    public var favoredTools: [WispTool] {
        switch self {
        case .study: [.quizMe, .reviewCards, .lectureNotes, .studySession, .reader, .notes, .focus]
        case .dev: [.webInspector, .hardReload, .copyMarkdownLink, .splitView, .notes, .reader]
        case .everyday: [.compareTabs, .reader, .miniPlayer, .boosts, .calmPresets, .pageWatch]
        }
    }

    /// Guesses a place from a Space's name and icon, for Spaces made before places existed and for imports.
    public static func guess(name: String, icon: String) -> SpacePlace {
        if icon == "wisp.study" { return .study }
        if icon == "wisp.code" { return .dev }
        let words = name.lowercased()
        let study = ["school", "class", "study", "uni", "college", "course", "homework", "bio", "chem", "math", "calc",
                     "physics", "history", "lit", "english", "spanish", "french", "econ", "psych", "exam", "lecture",
                     "101", "201"]
        let dev = ["dev", "code", "coding", "build", "project", "github", "work on", "hack", "engineering", "api",
                   "frontend", "backend", "localhost", "side project"]
        if dev.contains(where: { words.contains($0) }) { return .dev }
        if study.contains(where: { words.contains($0) }) { return .study }
        return .everyday
    }
#endif
}
