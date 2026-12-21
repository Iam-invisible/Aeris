import Foundation
import NaturalLanguage
import WebKit

/// Works out what language a page is in, so the app only offers translation when it's useful.
/// `<html lang>` is often missing or wrong (templates ship with `lang="en"`), so it's only trusted when
/// the text agrees with it; otherwise the on-device language recognizer decides, and says nothing
/// rather than guess.
enum PageLanguageDetector {
    /// Below this the recognizer's best guess isn't trusted.
    static let minimumConfidence = 0.6
    /// The declared language is accepted when the recognizer gives it at least this much.
    static let declaredLanguageConfidence = 0.3
    /// Fewer letters than this is too little text to judge.
    static let minimumLetters = 20

    @MainActor
    static func detect(in webView: WKWebView) async -> Locale.Language? {
        guard let sample = try? await PageTranslationScript.languageSample(in: webView) else { return nil }
        // The recognizer is a little slow (and loads its model the first time): keep it off the main thread.
        return await Task.detached(priority: .utility) { detect(declared: sample.lang, text: sample.text) }.value
    }

    /// The decision itself, separate from the page so it can be tested directly.
    static func detect(declared: String?, text: String) -> Locale.Language? {
        guard text.unicodeScalars.lazy.filter(\.properties.isAlphabetic).count >= minimumLetters else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        let hypotheses = recognizer.languageHypotheses(withMaximum: 3)

        if let declared = declaredLanguage(declared),
           let match = hypotheses.first(where: { Locale.Language(identifier: $0.key.rawValue).languageCode == declared.languageCode }),
           match.value >= declaredLanguageConfidence {
            return declared
        }
        guard let best = hypotheses.max(by: { $0.value < $1.value }), best.value >= minimumConfidence,
              best.key != .undetermined else { return nil }
        return Locale.Language(identifier: best.key.rawValue)
    }

    /// `en_US`, ` EN-us ` and `en-US` all mean the same; empty or unparseable values mean "not declared".
    static func declaredLanguage(_ value: String?) -> Locale.Language? {
        guard let value = value?.trimmingCharacters(in: .whitespaces), !value.isEmpty else { return nil }
        let language = Locale.Language(identifier: value.replacingOccurrences(of: "_", with: "-"))
        return language.languageCode == nil ? nil : language
    }

    /// True when translating between the two would be pointless (`en-US` and `en-GB`, say). Chinese
    /// scripts count as different languages, because translating between them is useful.
    static func isSameLanguage(_ a: Locale.Language, _ b: Locale.Language) -> Bool {
        guard a.languageCode == b.languageCode else { return false }
        let scriptA = Locale.Language(identifier: a.maximalIdentifier).script
        let scriptB = Locale.Language(identifier: b.maximalIdentifier).script
        return scriptA == scriptB
    }
}
