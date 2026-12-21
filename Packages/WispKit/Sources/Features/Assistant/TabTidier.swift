import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// One tab as the tidy-up sees it.
public struct TidyInput: Sendable {
    public var id: UUID
    public var title: String
    public var host: String

    public init(id: UUID, title: String, host: String) {
        self.id = id
        self.title = title
        self.host = host
    }
}

/// Asks the on-device model to group tabs by topic, name the groups and spot tabs that look finished.
/// The model only sees titles and site names, never page contents.
public enum TabTidier {
    /// More tabs than this would make the prompt too long; the rest stay where they are.
    public static let maxTabs = 60

    @MainActor
    public static func plan(for tabs: [TidyInput]) async throws -> TidyPlan {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let tabs = Array(tabs.prefix(maxTabs))
        let lines = tabs.enumerated().map { (number: $0.offset + 1, title: String($0.element.title.prefix(80)),
                                             host: $0.element.host) }
        let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.tidyInstructions)
        let response = try await session.respond(to: AssistantPrompts.tidyPrompt(tabs: lines),
                                                 generating: TidySuggestion.self)
        let suggestion = response.content
        return TidyPlan.make(groups: suggestion.groups.map { ($0.name, $0.tabs) }, finished: suggestion.finished,
                             tabIDs: tabs.map(\.id))
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// The friendly message for an error from `plan(for:)`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct TidySuggestion {
    @Generable
    struct Group {
        @Guide(description: "A short name for the group, one to three words, in sentence case")
        var name: String
        @Guide(description: "The numbers of the tabs in this group")
        var tabs: [Int]
    }

    @Guide(description: "Groups of related tabs, from most to fewest tabs", .maximumCount(8))
    var groups: [Group]
    @Guide(description: "Numbers of tabs that look finished: duplicates, sign-in pages, search results already used")
    var finished: [Int]
}
#endif
