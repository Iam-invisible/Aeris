import Foundation

/// Exchange rates against the euro, as the European Central Bank publishes them each working day.
public struct CurrencyRates: Codable, Equatable, Sendable {
    /// Currency code → units per euro. Always contains "EUR" = 1.
    public var perEuro: [String: Double]
    /// The day the bank set the rates.
    public var date: Date
    /// When Wisp fetched them.
    public var fetched: Date

    public init(perEuro: [String: Double], date: Date, fetched: Date) {
        var rates = perEuro
        rates["EUR"] = 1
        self.perEuro = rates
        self.date = date
        self.fetched = fetched
    }

    /// Rates are fetched again after a day.
    public static let lifetime: TimeInterval = 24 * 3600
    /// The bank's daily file (about 2 KB, no key or account needed).
    public static let sourceURL = URL(string: "https://www.ecb.europa.eu/stats/eurofxref/eurofxref-daily.xml")!

    public func isStale(now: Date) -> Bool { now.timeIntervalSince(fetched) > Self.lifetime }

    public func convert(_ amount: Double, from: String, to: String) -> Double? {
        guard let a = perEuro[from], let b = perEuro[to], a > 0 else { return nil }
        return amount / a * b
    }

    /// Reads the bank's XML (`<Cube time="2026-12-01">` with `<Cube currency="USD" rate="1.05"/>` lines).
    public static func parseECB(_ data: Data, fetched: Date) -> CurrencyRates? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        var rates: [String: Double] = [:]
        let pattern = try! NSRegularExpression(pattern: #"currency=['"]([A-Z]{3})['"]\s+rate=['"]([0-9.]+)['"]"#)
        for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let code = Range(match.range(at: 1), in: text), let rate = Range(match.range(at: 2), in: text),
                  let value = Double(text[rate]), value > 0 else { continue }
            rates[String(text[code])] = value
        }
        guard rates.count >= 5 else { return nil }
        var date = fetched
        if let regex = try? NSRegularExpression(pattern: #"time=['"](\d{4}-\d{2}-\d{2})['"]"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let range = Range(match.range(at: 1), in: text) {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withFullDate]
            date = formatter.date(from: String(text[range])) ?? fetched
        }
        return CurrencyRates(perEuro: rates, date: date, fetched: fetched)
    }
}

/// "€40 in $", "40 eur to usd", "$100 in yen", "100 usd in gbp", "£12.50 to euros".
enum CurrencyAnswers {
    struct Question: Equatable {
        let amount: Double
        let from: String
        let to: String
    }

    static func answer(for text: String, rates: CurrencyRates?, locale: Locale) -> InlineAnswer? {
        guard let question = parse(text) else { return nil }
        guard let rates else {
            return InlineAnswer(kind: .currency, result: "\(question.from) to \(question.to)",
                                detail: "Rates load the first time you're online", copyText: "")
        }
        guard let value = rates.convert(question.amount, from: question.from, to: question.to) else { return nil }
        let result = money(value, code: question.to, locale: locale)
        let day = rates.date.formatted(.dateTime.month(.abbreviated).day().locale(locale))
        return InlineAnswer(kind: .currency, result: result,
                            detail: "\(money(question.amount, code: question.from, locale: locale)) · rates from \(day)",
                            copyText: InlineAnswers.format(value, digits: 2, locale: locale))
    }

    static func parse(_ text: String) -> Question? {
        guard let (left, right) = InlineAnswers.split(text), let to = code(right) else { return nil }
        let lower = left.lowercased().trimmingCharacters(in: .whitespaces)
        // A symbol or code in front ("€40", "usd 40") or behind ("40€", "40 eur").
        if let firstDigit = lower.firstIndex(where: \.isNumber) {
            let before = String(lower[..<firstDigit]).trimmingCharacters(in: .whitespaces)
            let rest = lower[firstDigit...]
            let numberEnd = rest.firstIndex { !($0.isNumber || $0 == "." || $0 == "," || $0 == "k") } ?? rest.endIndex
            guard let amount = InlineAnswers.number(String(rest[..<numberEnd])) else { return nil }
            let after = String(rest[numberEnd...]).trimmingCharacters(in: .whitespaces)
            let fromWord = before.isEmpty ? after : before
            guard !fromWord.isEmpty, after.isEmpty || before.isEmpty, let from = code(fromWord), from != to else { return nil }
            return Question(amount: amount, from: from, to: to)
        }
        return nil
    }

    /// The currency a symbol, code or word means. "$" is US dollars and "¥" yen unless written "C$", "A$", "CN¥"…
    static func code(_ raw: String) -> String? {
        let word = raw.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?."))).lowercased()
        guard !word.isEmpty else { return nil }
        if let code = names[word] { return code }
        if word.hasSuffix("s"), let code = names[String(word.dropLast())] { return code }
        let upper = word.uppercased()
        if upper.count == 3, known.contains(upper) { return upper }
        return nil
    }

    static let known: Set<String> = ["USD", "EUR", "JPY", "BGN", "CZK", "DKK", "GBP", "HUF", "PLN", "RON", "SEK", "CHF",
                                     "ISK", "NOK", "TRY", "AUD", "BRL", "CAD", "CNY", "HKD", "IDR", "ILS", "INR", "KRW",
                                     "MXN", "MYR", "NZD", "PHP", "SGD", "THB", "ZAR"]

    static let names: [String: String] = [
        "$": "USD", "us$": "USD", "dollar": "USD", "buck": "USD", "usd": "USD", "us dollar": "USD",
        "€": "EUR", "euro": "EUR", "eur": "EUR",
        "£": "GBP", "pound": "GBP", "quid": "GBP", "gbp": "GBP", "sterling": "GBP",
        "¥": "JPY", "yen": "JPY", "jp¥": "JPY", "cn¥": "CNY", "yuan": "CNY", "rmb": "CNY", "renminbi": "CNY",
        "₹": "INR", "rupee": "INR", "₩": "KRW", "won": "KRW", "c$": "CAD", "ca$": "CAD", "canadian dollar": "CAD",
        "a$": "AUD", "au$": "AUD", "australian dollar": "AUD", "nz$": "NZD", "hk$": "HKD", "s$": "SGD",
        "chf": "CHF", "franc": "CHF", "swiss franc": "CHF", "r$": "BRL", "real": "BRL", "reais": "BRL",
        "peso": "MXN", "mx$": "MXN", "₺": "TRY", "lira": "TRY", "zł": "PLN", "zloty": "PLN", "kr": "SEK",
        "krona": "SEK", "kronor": "SEK", "krone": "NOK", "₪": "ILS", "shekel": "ILS", "rand": "ZAR", "baht": "THB", "฿": "THB",
        "ringgit": "MYR", "rupiah": "IDR", "forint": "HUF",
    ]

    static func money(_ value: Double, code: String, locale: Locale) -> String {
        value.formatted(.currency(code: code).precision(.fractionLength(code == "JPY" || code == "KRW" ? 0 : 2)).locale(locale))
    }
}
