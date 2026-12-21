import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Picks out lasting facts someone said about themselves in a message ("I'm in my second year of nursing"),
/// for "Memory about you" set to Automatically. Only asked about messages that talk about the person
/// (`MemoryLearning.mightMentionSelf`), and everything it returns still goes through `MemoryText`'s rules.
public enum MemoryLearner {
    @MainActor
    public static func facts(in message: String) async -> [String] {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *), MemoryLearning.mightMentionSelf(message) else { return [] }
        let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.learnInstructions)
        guard let response = try? await session.respond(to: AssistantPrompts.learnPrompt(message),
                                                        generating: LearnedFacts.self) else { return [] }
        return response.content.facts.filter { MemoryLearning.accepts($0, from: message) }
        #else
        return []
        #endif
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct LearnedFacts {
    @Guide(description: "Lasting facts the person said about themselves, each starting with You or Your. Usually none.",
           .maximumCount(3))
    var facts: [String]
}
#endif
