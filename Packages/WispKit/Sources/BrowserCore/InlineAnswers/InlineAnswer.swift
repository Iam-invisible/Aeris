import Foundation

/// A quick answer shown as the command bar's first row ("5 pm PST in London" → "1:00 AM tomorrow in London").
/// Return copies the answer.
public struct InlineAnswer: Equatable, Sendable {
    public enum Kind: String, Sendable { case time, unit, currency, calculation }

    public var kind: Kind
    /// The answer, large ("340.19 g").
    public var result: String
    /// What it answers ("12 oz in grams"), or a note ("Rates from Dec 1").
    public var detail: String
    /// What Return copies.
    public var copyText: String

    public init(kind: Kind, result: String, detail: String, copyText: String) {
        self.kind = kind
        self.result = result
        self.detail = detail
        self.copyText = copyText
    }
}

/// Reads what's typed in the command bar and answers it when it's a time-zone, unit or currency question.
///
/// Why pure parsing here: it runs on every keystroke, so it must be fast and must never reach the network. Currency
/// rates are passed in (the app fetches them lazily, at most once a day, and keeps them for offline use).
public enum InlineAnswers {
    /// Something that needs currency rates: the app loads them, then asks again.
    public static func wantsCurrencyRates(_ text: String) -> Bool {
        CurrencyAnswers.parse(text) != nil
    }

    public static func answer(for text: String, now: Date = .now, timeZone: TimeZone = .current,
                              locale: Locale = .current, rates: CurrencyRates? = nil) -> InlineAnswer? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4, trimmed.count <= 80, !trimmed.hasPrefix("!"), !trimmed.hasPrefix("/"),
              !trimmed.contains("://") else { return nil }
        if let answer = TimeZoneAnswers.answer(for: trimmed, now: now, here: timeZone, locale: locale) { return answer }
        if let answer = CurrencyAnswers.answer(for: trimmed, rates: rates, locale: locale) { return answer }
        return UnitAnswers.answer(for: trimmed, locale: locale)
    }

    /// "in", "to", "as", "into" or "=" between the two halves of a question.
    static func split(_ text: String) -> (String, String)? {
        let lower = text.lowercased()
        for separator in [" in ", " to ", " into ", " as ", " = ", "=", " → ", " -> "] {
            if let range = lower.range(of: separator, options: .backwards) {
                let left = String(text[text.startIndex..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                let right = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                if !left.isEmpty, !right.isEmpty { return (left, right) }
            }
        }
        return nil
    }

    /// A number written with a decimal point or comma, and k/m suffixes ("1.5k").
    static func number(_ text: String) -> Double? {
        var cleaned = text.trimmingCharacters(in: .whitespaces).lowercased()
        var multiplier = 1.0
        if cleaned.hasSuffix("k") { multiplier = 1_000; cleaned.removeLast() }
        else if cleaned.hasSuffix("m") && cleaned.dropLast().allSatisfy({ $0.isNumber || $0 == "." || $0 == "," }) {
            multiplier = 1_000_000
            cleaned.removeLast()
        }
        // "1,234.5" and "1.234,5" both work; a lone comma with 1–2 digits after it is a decimal comma.
        if cleaned.contains(","), cleaned.contains(".") {
            cleaned = cleaned.lastIndex(of: ",")! > cleaned.lastIndex(of: ".")!
                ? cleaned.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")
                : cleaned.replacingOccurrences(of: ",", with: "")
        } else if let comma = cleaned.lastIndex(of: ",") {
            let after = cleaned.distance(from: comma, to: cleaned.endIndex) - 1
            cleaned = after <= 2 ? cleaned.replacingOccurrences(of: ",", with: ".") : cleaned.replacingOccurrences(of: ",", with: "")
        }
        cleaned = cleaned.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: " ", with: "")
        guard !cleaned.isEmpty, cleaned.allSatisfy({ $0.isNumber || $0 == "." || $0 == "-" }), let value = Double(cleaned) else { return nil }
        return value * multiplier
    }

    /// A number for people: up to `digits` decimals, trailing zeros dropped, grouped ("1,234.5").
    static func format(_ value: Double, digits: Int = 2, locale: Locale) -> String {
        let magnitude = abs(value)
        let decimals = magnitude >= 100 ? min(digits, 2) : magnitude >= 1 ? max(digits, 2) : max(digits, 4)
        return value.formatted(.number.precision(.fractionLength(0...decimals)).locale(locale))
    }
}
