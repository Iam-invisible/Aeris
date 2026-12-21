import Foundation
import Translation

/// Whether a language pair can be translated on this Mac, without the app having to import Translation.
public enum PageTranslationAvailability: Equatable, Sendable {
    /// The languages are downloaded; translation starts right away.
    case installed
    /// Supported, but macOS has to download the languages first (it asks the user).
    case downloadable
    case unsupported

    init(_ status: LanguageAvailability.Status) {
        switch status {
        case .installed: self = .installed
        case .supported: self = .downloadable
        default: self = .unsupported
        }
    }

    /// Asks the Translation framework. `LanguageAvailability` isn't `Sendable`, so it's created and used
    /// here, off the main actor, and never shared.
    nonisolated static func check(from source: Locale.Language, to target: Locale.Language) async -> Self {
        Self(await LanguageAvailability().status(from: source, to: target))
    }
}
