import Foundation
import Translation

/// Failures the module raises itself, plus the mapping from any translation error to the short,
/// friendly message shown in `PageTranslationState.failed`.
enum PageTranslationError: Error, Equatable {
    case nothingToTranslate
    case sameLanguage
    case unsupported
    case unknownLanguage

    /// The message for any error a translation run can throw.
    static func message(for error: any Error) -> String {
        if let error = error as? PageTranslationError {
            switch error {
            case .nothingToTranslate: return "There's no text to translate on this page."
            case .sameLanguage: return "This page is already in your language."
            case .unsupported: return "This language can't be translated yet."
            case .unknownLanguage: return "Couldn't tell what language this page is in."
            }
        }
        if TranslationError.unableToIdentifyLanguage ~= error { return "Couldn't tell what language this page is in." }
        if TranslationError.nothingToTranslate ~= error { return "There's no text to translate on this page." }
        if TranslationError.unsupportedSourceLanguage ~= error || TranslationError.unsupportedTargetLanguage ~= error
            || TranslationError.unsupportedLanguagePairing ~= error {
            return "This language can't be translated yet."
        }
        if #available(macOS 26.0, *), TranslationError.notInstalled ~= error {
            return "The language isn't downloaded yet."
        }
        return "Translation didn't work. Try again."
    }
}
