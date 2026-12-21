import Foundation

/// A key with modifiers, such as ⇧⌘T. Kept free of AppKit so it can be stored in settings and tested;
/// the Shell turns it into a menu item's key equivalent and reads it back from key presses.
public struct KeyShortcut: Codable, Hashable, Sendable {
    /// Modifier keys, in the order macOS shows them: ⌃ ⌥ ⇧ ⌘.
    public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)
    }

    /// Keys that aren't a printable character.
    public enum NamedKey: String, CaseIterable, Sendable {
        case left, right, up, down, delete, forwardDelete, `return`, tab, escape, space, home, end, pageUp, pageDown
        case f1, f2, f3, f4, f5, f6, f7, f8, f9, f10, f11, f12

        public var glyph: String {
            switch self {
            case .left: "←"
            case .right: "→"
            case .up: "↑"
            case .down: "↓"
            case .delete: "⌫"
            case .forwardDelete: "⌦"
            case .return: "↩"
            case .tab: "⇥"
            case .escape: "⎋"
            case .space: "Space"
            case .home: "↖"
            case .end: "↘"
            case .pageUp: "⇞"
            case .pageDown: "⇟"
            default: rawValue.uppercased()
            }
        }

        public var isFunctionKey: Bool { rawValue.hasPrefix("f") && rawValue.count > 1 && rawValue.dropFirst().allSatisfy(\.isNumber) }
    }

    /// A lowercase character ("t", "]", "2") or a `NamedKey` raw value ("left", "f5").
    public var key: String
    public var modifiers: Modifiers

    public init(_ key: String, _ modifiers: Modifiers = .command) {
        self.key = key.count == 1 ? key.lowercased() : key
        self.modifiers = modifiers
    }

    public init(_ key: NamedKey, _ modifiers: Modifiers = .command) {
        self.init(key.rawValue, modifiers)
    }

    public var namedKey: NamedKey? { key.count > 1 ? NamedKey(rawValue: key) : nil }

    /// "⇧⌘T", "⌥⌘←", "⌃⌘Space".
    public var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + (namedKey?.glyph ?? key.uppercased())
    }

    /// A menu shortcut needs ⌘ or ⌃, so typing in pages never triggers it. Function keys work alone.
    public var hasRequiredModifier: Bool {
        !modifiers.isDisjoint(with: [.command, .control]) || namedKey?.isFunctionKey == true
    }
}
