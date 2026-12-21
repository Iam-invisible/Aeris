import BrowserCore
import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Suggests a readable name for a downloaded file with a name like "f8a7c9e2.pdf", from the page it came from.
/// The model sees the file name, the page title and the site, not the file itself.
public enum DownloadNamer {
    /// A cleaned-up name that keeps the file's extension, or nil if the model had nothing better.
    @MainActor
    public static func suggestion(for filename: String, pageTitle: String?, host: String?) async throws -> String? {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        guard DownloadNaming.hasContext(filename: filename, pageTitle: pageTitle) else { return nil }
        let session = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
        let response = try await session.respond(
            to: AssistantPrompts.downloadNamePrompt(filename: filename, pageTitle: pageTitle, host: host),
            generating: FileNameSuggestion.self)
        return DownloadNaming.sanitized(response.content.name, original: filename)
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
struct FileNameSuggestion {
    @Guide(description: "A short, descriptive file name without the extension, in sentence case")
    var name: String
}
#endif
