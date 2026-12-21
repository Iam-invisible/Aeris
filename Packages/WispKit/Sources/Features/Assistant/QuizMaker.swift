import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Turns a page (or its Reader article) into study items with the on-device model: questions with short
/// answers, plausible wrong answers and a line of explanation. `QuizBuilder` makes flashcards and quizzes of them.
/// Long pages are read in up to three parts, each in a fresh session so no prompt is too long.
public enum QuizMaker {
    /// About this many items come from a page.
    public static let itemsPerPage = 6

    @MainActor
    public static func items(for page: PageText, progress: @MainActor (String) -> Void = { _ in }) async throws -> [StudyItemDraft] {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let parts = TextChunker.chunks(page.text, maxCharacters: AssistantPrompts.pageTextBudget, maxChunks: 3)
        guard !parts.isEmpty else { return [] }
        let perPart = max(2, Int((Double(itemsPerPage) / Double(parts.count)).rounded(.up)))
        var drafts: [StudyItemDraft] = []
        for (offset, part) in parts.enumerated() {
            try Task.checkCancellation()
            if parts.count > 1 { progress("Reading part \(offset + 1) of \(parts.count)…") }
            let session = LanguageModelSession(model: .default, instructions: StudyPrompts.quizInstructions)
            let prompt = StudyPrompts.quizPrompt(title: page.title, text: part, count: perPart, part: offset + 1, of: parts.count)
            let response = try await session.respond(to: prompt, generating: StudyItemsSuggestion.self)
            drafts += response.content.items.map {
                StudyItemDraft(question: $0.question, answer: $0.answer, wrongAnswers: $0.wrongAnswers, explanation: $0.explanation)
            }
        }
        return QuizBuilder.clean(drafts)
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// The friendly message for an error from `items(for:)`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct StudyItemsSuggestion {
    @Generable
    struct Item {
        @Guide(description: "A question about one main idea, fact or term from the text")
        var question: String
        @Guide(description: "The correct answer, a few words or one short sentence")
        var answer: String
        @Guide(description: "Three plausible but wrong answers, each as short as the correct one", .count(3))
        var wrongAnswers: [String]
        @Guide(description: "One sentence on why the answer is right, from the text")
        var explanation: String
    }

    @Guide(description: "Study questions covering different ideas from the text", .maximumCount(8))
    var items: [Item]
}
#endif
