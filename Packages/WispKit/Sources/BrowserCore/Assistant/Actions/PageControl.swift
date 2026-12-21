import Foundation

/// A button, link, field or section heading on the page, as the page actions script lists it. The assistant
/// names what it wants ("Add to cart", "the search box", "Reviews"); `PageControlMatcher` finds it here, and
/// `ref` tells the script which element to act on.
public struct PageControl: Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case link, button, field, checkbox, choice, section
    }

    /// Which form the control belongs to, which decides whether submitting it needs a confirm.
    public enum FormRole: String, Codable, Sendable {
        case none, search, other
    }

    /// Index in the script's own list for this snapshot.
    public var ref: Int
    public var kind: Kind
    /// What a person sees: the text, aria-label, placeholder or field label.
    public var label: String
    /// For fields: the input type (text, search, email, password…).
    public var inputType: String?
    /// For fields: the `autocomplete` value, which tells card and password fields apart.
    public var autocomplete: String?
    /// For fields: the `name` or `id`.
    public var name: String?
    public var form: FormRole
    /// A button that submits its form.
    public var isSubmit: Bool
    /// For links: the address.
    public var href: String?
    public var isFocused: Bool
    public var isOnScreen: Bool
    /// For a step on a page that opens later: what that page was searched for ("everything on fire"), so "Play"
    /// means the result's Play ("Play Everything On Fire by …"), not the player bar's.
    public var searchedFor: String?

    public init(ref: Int, kind: Kind, label: String, inputType: String? = nil, autocomplete: String? = nil,
                name: String? = nil, form: FormRole = .none, isSubmit: Bool = false, href: String? = nil,
                isFocused: Bool = false, isOnScreen: Bool = true, searchedFor: String? = nil) {
        self.ref = ref
        self.kind = kind
        self.label = label
        self.inputType = inputType
        self.autocomplete = autocomplete
        self.name = name
        self.form = form
        self.isSubmit = isSubmit
        self.href = href
        self.isFocused = isFocused
        self.isOnScreen = isOnScreen
        self.searchedFor = searchedFor
    }

    /// The `ref` of a control on a page that isn't open yet. A step planned after "open spotify.com" names what it
    /// wants ("Play"); the window finds it once that page has loaded, and checks it again before acting.
    public static let laterRef = -1

    public var isOnLaterPage: Bool { ref == Self.laterRef }

    /// What a step wants on a page that opens earlier in the plan, judged by its words alone until it's found.
    public static func onLaterPage(_ target: String, purpose: PageControlMatcher.Purpose) -> PageControl {
        let kind: Kind = switch purpose {
        case .click: .button
        case .fill: .field
        case .scroll: .section
        }
        let isSearch = purpose == .fill && " \(PageControlMatcher.normalized(target)) ".contains(" search ")
        return PageControl(ref: laterRef, kind: kind, label: target, form: isSearch ? .search : .other)
    }

    /// Words that mean a press can't be taken back: buying, paying, sending, posting, deleting, signing out.
    static let sensitiveWords: [String] = [
        "buy", "purchase", "pay", "checkout", "check out", "place order", "order now", "complete order",
        "confirm", "send", "submit", "post", "publish", "tweet", "reply", "delete", "remove", "discard", "erase",
        "subscribe", "unsubscribe", "sign out", "log out", "logout", "transfer", "donate", "book now", "reserve",
        "apply", "accept", "agree", "upload", "cancel subscription", "cancel order", "close account",
    ]

    /// The label names something that can't be taken back.
    public var soundsSensitive: Bool {
        let text = PageControlMatcher.normalized(label)
        guard !text.isEmpty else { return false }
        let padded = " \(text) "
        return Self.sensitiveWords.contains { padded.contains(" \($0) ") }
    }

    /// Clicking it submits a form other than a search, or its label says buy, send, delete and the like.
    public var clickNeedsConfirmation: Bool {
        if soundsSensitive { return true }
        return kind == .button && isSubmit && form != .search
    }

    /// Submitting this field's form sends something other than a search.
    public var submitNeedsConfirmation: Bool { form != .search }

    /// Password, card, bank and one-time code fields: the assistant never types into them.
    public var isPrivateField: Bool {
        guard kind == .field else { return false }
        let type = (inputType ?? "").lowercased()
        if type == "password" { return true }
        let auto = (autocomplete ?? "").lowercased()
        if auto.hasPrefix("cc-") || auto.contains("password") || auto.contains("one-time-code") { return true }
        let words = PageControlMatcher.normalized([name ?? "", label].joined(separator: " "))
        let privateWords = ["password", "passcode", "card number", "cardnumber", "ccnum", "cvv", "cvc", "iban",
                            "routing", "account number", "ssn", "social security"]
        return privateWords.contains { words.contains($0) }
    }
}

/// Finds the control the assistant means by a few words, the way a person would: exact label first, then
/// labels that start with or contain the words, preferring controls of the right kind that are on screen.
public enum PageControlMatcher {
    public enum Purpose: Sendable {
        case click, fill, scroll
    }

    /// The best control for `target`, or nil when nothing is a reasonable match.
    /// Like `best(for:purpose:in:)`, for a step that comes after a search: the control must still be what the step
    /// says ("Play"), and among those the one that names most of what was searched wins ("Play Everything On
    /// Fire by Maia Toakley", not the player bar's "Play" or "Play Maia Toakley"). Nil until at least half of the
    /// searched words show up on one of them, so the caller keeps waiting for the results instead of pressing
    /// something else.
    public static func best(for target: String, after searched: String?, purpose: Purpose,
                            in controls: [PageControl]) -> PageControl? {
        guard let searched else { return best(for: target, purpose: purpose, in: controls) }
        let wanted = normalized(target)
        let searchedWords = Set(normalized(searched).split(separator: " ").map(String.init)).subtracting(fillerWords)
        guard !wanted.isEmpty, !searchedWords.isEmpty else { return best(for: target, purpose: purpose, in: controls) }
        let needed = (searchedWords.count + 1) / 2
        var best: (control: PageControl, rank: Int)?
        for control in controls where allowed(control, for: purpose) {
            let fit = score(wanted, against: control)
            guard fit > 0 else { continue }
            let words = Set(normalized(control.label).split(separator: " ").map(String.init))
            let found = searchedWords.intersection(words).count
            guard found >= needed else { continue }
            let rank = found * 1_000 + (control.isOnScreen ? 100 : 0) + fit
            if best == nil || rank > best!.rank { best = (control, rank) }
        }
        return best?.control
    }

    public static func best(for target: String, purpose: Purpose, in controls: [PageControl]) -> PageControl? {
        let wanted = normalized(target)
        let candidates = controls.filter { allowed($0, for: purpose) }
        if purpose == .fill {
            if let field = searchFieldShortcut(wanted, in: candidates) { return field }
        }
        guard !wanted.isEmpty else {
            // "this box": the focused field, or the only field.
            if purpose == .fill {
                return candidates.first(where: \.isFocused) ?? (candidates.count == 1 ? candidates.first : nil)
            }
            return nil
        }
        var best: (control: PageControl, score: Int)?
        for control in candidates {
            var score = self.score(wanted, against: control)
            guard score > 0 else { continue }
            if control.isOnScreen { score += 3 }
            if purpose == .scroll, control.kind == .section { score += 5 }
            if purpose == .click, control.kind == .button { score += 1 }
            if best == nil || score > best!.score { best = (control, score) }
        }
        return best?.control
    }

    static func allowed(_ control: PageControl, for purpose: Purpose) -> Bool {
        switch purpose {
        case .click: [.link, .button, .checkbox].contains(control.kind)
        case .fill: control.kind == .field
        case .scroll: true
        }
    }

    /// "search", "search box", "search bar", "search field": the page's search field.
    static func searchFieldShortcut(_ wanted: String, in fields: [PageControl]) -> PageControl? {
        let words = Set(wanted.split(separator: " ").map(String.init))
        guard words.contains("search"), words.isSubset(of: ["search", "box", "bar", "field", "the", "this", "input"])
        else { return nil }
        return fields.first { $0.inputType == "search" || $0.form == .search }
            ?? fields.first { normalized($0.label + " " + ($0.name ?? "")).contains("search") }
    }

    /// 0 for no match. Exact 100, starts with 80, whole phrase inside 60, every word present 40, some words 10–30.
    static func score(_ wanted: String, against control: PageControl) -> Int {
        let texts = [control.label, control.name ?? ""].map(normalized).filter { !$0.isEmpty }
        var best = 0
        for text in texts {
            if text == wanted { best = max(best, 100); continue }
            if text.hasPrefix(wanted + " ") || (wanted.count > 3 && text.hasPrefix(wanted)) { best = max(best, 80); continue }
            if " \(text) ".contains(" \(wanted) ") { best = max(best, 60); continue }
            let have = Set(text.split(separator: " "))
            let want = wanted.split(separator: " ").filter { !fillerWords.contains(String($0)) }
            guard !want.isEmpty else { continue }
            let found = want.filter(have.contains).count
            if found == want.count { best = max(best, 40) } else if found > 0 {
                best = max(best, 10 + 20 * found / want.count)
            }
        }
        // A short label shouldn't win on one shared filler-ish word: "Add to cart" isn't "Add".
        return best >= 20 ? best : 0
    }

    static let fillerWords: Set<String> = ["the", "a", "an", "button", "link", "this", "that", "on", "box", "field",
                                           "section", "to", "of"]

    /// Lowercased, punctuation turned into spaces, spaces collapsed.
    public static func normalized(_ text: String) -> String {
        let mapped = text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " }
        return String(mapped).split(separator: " ").joined(separator: " ")
    }
}
