import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Asks the on-device model to compare a few pages side by side (products, places, plans). It sees the pages'
/// titles and the start of their text, on the Mac; `ComparisonTable.make` cleans up what comes back.
public enum TabComparer {
    @MainActor
    public static func compare(_ pages: [PageText]) async throws -> ComparisonTable {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let pages = Array(pages.prefix(ComparisonTable.maxTabs))
        let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.compareInstructions)
        let prompt = AssistantPrompts.comparePrompt(pages: pages.map { ($0.title, $0.text) })
        let response = try await session.respond(to: prompt, generating: ComparisonSuggestion.self)
        return ComparisonTable.make(columns: pages.map(\.title),
                                    rows: response.content.rows.map { (label: $0.label, values: $0.values) })
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// The friendly message for an error from `compare(_:)`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct ComparisonSuggestion {
    @Generable
    struct Row {
        @Guide(description: "What's compared, like Price or Battery life, one to three words")
        var label: String
        @Guide(description: "One short value per page, in page order. Use — when a page doesn't say")
        var values: [String]
    }

    @Guide(description: "The things worth comparing, most important first", .maximumCount(10))
    var rows: [Row]
}
#endif
