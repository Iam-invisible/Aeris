import Foundation

/// Text typed into one field of a page, kept so it can be put back after the tab crashed, closed or reloaded.
public struct TypedTextDraft: Codable, Equatable, Sendable, Identifiable {
    /// `PageKey` of the page.
    public var page: String
    /// How the page script finds the field again (`#id`, `[name=…]` or a short path).
    public var field: String
    /// The field's label or placeholder, for the chip ("Comment").
    public var label: String
    public var text: String
    public var saved: Date

    public var id: String { page + "\u{1F}" + field }

    public init(page: String, field: String, label: String, text: String, saved: Date) {
        self.page = page
        self.field = field
        self.label = label
        self.text = text
        self.saved = saved
    }
}

/// What the page script tells Wisp about a field, so Wisp can double-check it isn't sensitive.
public struct TypedTextField: Equatable, Sendable {
    public var type: String
    public var autocomplete: String
    public var name: String
    public var id: String

    public init(type: String, autocomplete: String = "", name: String = "", id: String = "") {
        self.type = type
        self.autocomplete = autocomplete
        self.name = name
        self.id = id
    }
}

/// Which fields are never kept, how long text is kept, and how much.
///
/// Why rules in Swift as well as in the page script: the script is the first filter, but a page can change a
/// field after the script looked. Checking again here means a password or card number is never written down.
public enum TypedTextPolicy {
    /// Drafts are deleted 24 hours after they were last saved.
    public static let lifetime: TimeInterval = 24 * 3600
    /// Shorter text isn't worth putting back.
    public static let minimumLength = 3
    /// Longer text is cut (a pasted book isn't a draft).
    public static let maximumLength = 20_000
    /// At most this many drafts are kept; the oldest go first.
    public static let maximumDrafts = 200

    private static let sensitiveTypes: Set<String> = ["password", "hidden", "file", "email", "tel", "number", "date",
                                                      "datetime-local", "month", "week", "time", "color", "range",
                                                      "checkbox", "radio", "submit", "button", "image", "reset"]
    private static let sensitiveWords = ["password", "passwd", "pwd", "passcode", "pin", "otp", "one-time", "onetime",
                                         "2fa", "mfa", "totp", "verification", "verify", "security-code", "securitycode",
                                         "cvv", "cvc", "csc", "card", "ccnum", "cc-", "creditcard", "iban", "account-number",
                                         "routing", "ssn", "social-security", "taxid", "passport", "secret", "token",
                                         "apikey", "api-key", "api_key"]

    /// True for password, card, one-time-code and similar fields, and anything marked `autocomplete=off`.
    public static func isSensitive(_ field: TypedTextField) -> Bool {
        let type = field.type.lowercased()
        if sensitiveTypes.contains(type) { return true }
        let autocomplete = field.autocomplete.lowercased()
        if autocomplete.split(separator: " ").contains(where: { $0 == "off" || $0 == "one-time-code" || $0.hasPrefix("cc-")
                                                                 || $0.contains("password") }) {
            return true
        }
        let words = (field.name + " " + field.id).lowercased()
        return sensitiveWords.contains { words.contains($0) }
    }

    /// Text that's worth keeping: trimmed length within limits.
    public static func keepable(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minimumLength else { return nil }
        return text.count > maximumLength ? String(text.prefix(maximumLength)) : text
    }

    /// Text that looks like a card number or a long code, even in a plain text field, isn't kept.
    public static func looksSecret(_ text: String) -> Bool {
        let compact = text.filter { !$0.isWhitespace && $0 != "-" }
        if compact.count >= 12, compact.count <= 19, compact.allSatisfy(\.isNumber) { return true }
        if compact.count >= 4, compact.count <= 8, compact.allSatisfy(\.isNumber), text.count == compact.count { return true }
        return false
    }
}

/// Every kept draft, keyed by page and field. Stored encrypted on the Mac by the app; this is the pure part.
public struct TypedTextDrafts: Codable, Equatable, Sendable {
    public private(set) var drafts: [String: TypedTextDraft] = [:]

    public init() {}

    /// Saves (or with text that's too short, removes) a field's draft.
    public mutating func save(page: String, field: String, label: String, text: String, at date: Date) {
        let key = TypedTextDraft(page: page, field: field, label: label, text: "", saved: date).id
        guard let kept = TypedTextPolicy.keepable(text), !TypedTextPolicy.looksSecret(kept) else {
            drafts[key] = nil
            return
        }
        drafts[key] = TypedTextDraft(page: page, field: field, label: label, text: kept, saved: date)
        if drafts.count > TypedTextPolicy.maximumDrafts {
            let oldest = drafts.values.sorted { $0.saved < $1.saved }.prefix(drafts.count - TypedTextPolicy.maximumDrafts)
            for draft in oldest { drafts[draft.id] = nil }
        }
    }

    public mutating func remove(page: String, fields: [String]? = nil) {
        drafts = drafts.filter { _, draft in
            draft.page != page || (fields.map { !$0.contains(draft.field) } ?? false)
        }
    }

    /// Drops drafts older than the lifetime. Returns whether anything was dropped.
    @discardableResult
    public mutating func prune(now: Date) -> Bool {
        let before = drafts.count
        drafts = drafts.filter { now.timeIntervalSince($0.value.saved) < TypedTextPolicy.lifetime }
        return drafts.count != before
    }

    /// A page's drafts that are still fresh, longest first.
    public func drafts(for page: String, now: Date) -> [TypedTextDraft] {
        drafts.values
            .filter { $0.page == page && now.timeIntervalSince($0.saved) < TypedTextPolicy.lifetime }
            .sorted { $0.text.count > $1.text.count }
    }

    public var isEmpty: Bool { drafts.isEmpty }

    public mutating func removeAll() { drafts = [:] }

    /// "Put back what you typed?" chip text: one field's label, or a count.
    public static func summary(of drafts: [TypedTextDraft]) -> String {
        guard drafts.count == 1, let draft = drafts.first else {
            return "Put back what you typed in \(drafts.count) fields?"
        }
        let words = draft.text.split(whereSeparator: \.isWhitespace).count
        return words >= 3 ? "Put back what you typed? (\(words) words)" : "Put back what you typed?"
    }
}
