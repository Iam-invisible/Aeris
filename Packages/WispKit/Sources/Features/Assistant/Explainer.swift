import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// "Explain simply": rewrites a passage in plainer words and defines its hard terms, with the on-device model.
/// The plain version streams in as it's written (`update`); the terms arrive with it.
public enum Explainer {
    @MainActor
    public static func explain(_ passage: String, level: ExplainLevel, pageTitle: String?,
                               update: @MainActor (SimpleExplanation) -> Void) async throws -> SimpleExplanation {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let session = LanguageModelSession(model: .default, instructions: StudyPrompts.explainInstructions)
        let prompt = StudyPrompts.explainPrompt(passage, level: level, pageTitle: pageTitle)
        var latest = SimpleExplanation(text: "", terms: [])
        for try await snapshot in session.streamResponse(to: prompt, generating: ExplanationSuggestion.self) {
            try Task.checkCancellation()
            let partial = snapshot.content
            let terms = (partial.terms ?? []).compactMap { term -> (term: String, meaning: String)? in
                guard let name = term.term, let meaning = term.meaning else { return nil }
                return (name, meaning)
            }
            latest = SimpleExplanation.make(text: partial.explanation ?? "", terms: terms, passage: passage)
            update(latest)
        }
        return latest
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// The friendly message for an error from `explain`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct ExplanationSuggestion {
    @Generable
    struct Term {
        @Guide(description: "A hard or technical word or phrase exactly as it appears in the passage")
        var term: String
        @Guide(description: "What it means, in a few plain words")
        var meaning: String
    }

    @Guide(description: "The passage explained in plain, friendly words, keeping its meaning")
    var explanation: String
    @Guide(description: "The hard terms used in the passage, most important first", .maximumCount(5))
    var terms: [Term]
}
#endif
