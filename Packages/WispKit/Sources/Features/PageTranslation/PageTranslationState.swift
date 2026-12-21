import Foundation

/// Where a page's translation stands (per web view / tab). The app reads it to show the translate
/// button's state, a progress indicator, and the "Show original" option.
public enum PageTranslationState: Equatable, Sendable {
    case idle
    /// Waiting for the session or for the language download.
    case preparing
    case translating(progress: Double)
    case translated(from: Locale.Language, to: Locale.Language)
    /// A short, friendly, sentence-case message.
    case failed(String)
}
