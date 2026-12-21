import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Suggests a short name for a tab ("Web browser" for "Web browser - Wikipedia, the free encyclopedia").
/// The model sees only the tab's title and site, never the page.
public enum TabNamer {
    /// A cleaned-up short name, or nil if the model had nothing shorter.
    @MainActor
    public static func suggestion(for title: String, host: String?) async throws -> String? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
        let response = try await session.respond(to: AssistantPrompts.tabNamePrompt(title: title, host: host),
                                                 generating: TabNameSuggestion.self)
        // The model sometimes spells a name out ("Hypertext Transfer Protocol" for "HTTP - Wikipedia");
        // dropping the site's name is still a better tab name than the full title.
        return TabNaming.sanitized(response.content.name, original: title)
            ?? TabNaming.withoutSiteName(title, host: host)
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct TabNameSuggestion {
    @Guide(description: "A short tab name of 1 to 4 words, without the website's name")
    var name: String
}
#endif
