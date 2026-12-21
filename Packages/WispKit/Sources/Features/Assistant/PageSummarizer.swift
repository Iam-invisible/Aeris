import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// A one-off summary of a page, outside any chat: used for the card at the top of Reader. Long pages are
/// summarized in parts (each in a fresh session, so no prompt is too long), then combined.
public enum PageSummarizer {
    /// A few "• " bullet points about `page`.
    @MainActor
    public static func summary(of page: PageText) async throws -> String {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let parts = TextChunker.chunks(page.text, maxCharacters: AssistantPrompts.pageTextBudget, maxChunks: 4)
        if parts.count <= 1 {
            let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.pageInstructions(for: page))
            return try await session.respond(to: AssistantPrompts.summaryPrompt).content
        }
        var summaries: [String] = []
        for (offset, part) in parts.enumerated() {
            try Task.checkCancellation()
            let reader = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
            let response = try await reader.respond(to: AssistantPrompts.chunkSummaryPrompt(part, part: offset + 1, of: parts.count))
            summaries.append(response.content)
        }
        try Task.checkCancellation()
        let combiner = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
        return try await combiner.respond(to: AssistantPrompts.combineSummariesPrompt(summaries)).content
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// Friendly words for an error from `summary(of:)`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}
