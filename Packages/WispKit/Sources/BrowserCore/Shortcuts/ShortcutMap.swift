import Foundation

/// One shortcut the user changed. `shortcut == nil` means "no shortcut" (removed).
public struct ShortcutOverride: Codable, Equatable, Sendable {
    public var action: ShortcutAction
    public var shortcut: KeyShortcut?

    public init(action: ShortcutAction, shortcut: KeyShortcut?) {
        self.action = action
        self.shortcut = shortcut
    }
}

/// Decodes an override whose command a newer or older build doesn't know as nil, instead of failing.
struct LossyShortcutOverride: Decodable {
    let value: ShortcutOverride?

    init(from decoder: Decoder) throws {
        value = try? ShortcutOverride(from: decoder)
    }
}

/// Why a shortcut can't be used.
public enum ShortcutProblem: Equatable, Sendable {
    /// It has neither ⌘ nor ⌃, so it would fire while typing.
    case needsModifier
    /// macOS or Wisp uses it for something that can't be changed (Copy, Quit, Select Tab 1…).
    case reserved(String)

    public var message: String {
        switch self {
        case .needsModifier: "Use ⌘ or ⌃ with the key."
        case .reserved(let name): "That's used for \(name)."
        }
    }
}

/// Every command's shortcut: the preset's, with the user's changes on top. A preset shortcut that the user
/// gave to another command is dropped, so a key never does two things.
public struct ShortcutMap: Equatable, Sendable {
    public let preset: ShortcutPreset
    public let overrides: [ShortcutOverride]
    private let byAction: [ShortcutAction: KeyShortcut]

    public init(preset: ShortcutPreset, overrides: [ShortcutOverride] = []) {
        self.preset = preset
        self.overrides = overrides
        var changed: [ShortcutAction: KeyShortcut?] = [:]
        for override in overrides { changed[override.action] = override.shortcut }
        let claimed = Set(changed.values.compactMap { $0 })
        var map: [ShortcutAction: KeyShortcut] = [:]
        for action in ShortcutAction.allCases {
            if let override = changed[action] {
                if let override { map[action] = override }
            } else if let shortcut = preset.shortcut(for: action), !claimed.contains(shortcut) {
                map[action] = shortcut
            }
        }
        byAction = map
    }

    public func shortcut(for action: ShortcutAction) -> KeyShortcut? { byAction[action] }

    /// The command that uses a shortcut, if any.
    public func action(using shortcut: KeyShortcut) -> ShortcutAction? {
        ShortcutAction.allCases.first { byAction[$0] == shortcut }
    }

    public func isCustomized(_ action: ShortcutAction) -> Bool {
        shortcut(for: action) != preset.shortcut(for: action)
    }

    public var hasCustomizations: Bool { ShortcutAction.allCases.contains(where: isCustomized) }

    /// The overrides after giving `shortcut` to `action` (nil removes its shortcut). A command that had the
    /// same shortcut loses it and is returned, so Settings can say so. Overrides that match the preset are
    /// dropped, so changing a shortcut back is the same as resetting it.
    public func assigning(_ shortcut: KeyShortcut?, to action: ShortcutAction)
        -> (overrides: [ShortcutOverride], removedFrom: ShortcutAction?) {
        var wanted: [ShortcutAction: KeyShortcut?] = [:]
        for action in ShortcutAction.allCases { wanted[action] = byAction[action] }
        var removedFrom: ShortcutAction?
        if let shortcut, let other = self.action(using: shortcut), other != action {
            wanted[other] = .some(nil)
            removedFrom = other
        }
        wanted[action] = .some(shortcut)
        return (Self.overrides(for: wanted, preset: preset), removedFrom)
    }

    /// The overrides after resetting one command to the preset's shortcut. If another command now uses that
    /// shortcut, that one loses it.
    public func resetting(_ action: ShortcutAction) -> [ShortcutOverride] {
        assigning(preset.shortcut(for: action), to: action).overrides
    }

    private static func overrides(for wanted: [ShortcutAction: KeyShortcut?], preset: ShortcutPreset) -> [ShortcutOverride] {
        ShortcutAction.allCases.compactMap { action in
            let shortcut = wanted[action] ?? nil
            return shortcut == preset.shortcut(for: action) ? nil : ShortcutOverride(action: action, shortcut: shortcut)
        }
    }

    /// Nil when the shortcut can be given to a command.
    public static func problem(with shortcut: KeyShortcut) -> ShortcutProblem? {
        if let name = reservedName(for: shortcut) { return .reserved(name) }
        return shortcut.hasRequiredModifier ? nil : .needsModifier
    }

    /// What a fixed shortcut is used for, or nil if it's free to use.
    public static func reservedName(for shortcut: KeyShortcut) -> String? {
        reserved[shortcut]
    }

    private static let reserved: [KeyShortcut: String] = [
        KeyShortcut("q"): "Quit \(Brand.name)",
        KeyShortcut("h"): "Hide \(Brand.name)",
        KeyShortcut("h", [.option, .command]): "Hide Others",
        KeyShortcut("z"): "Undo",
        KeyShortcut("z", [.shift, .command]): "Redo",
        KeyShortcut("x"): "Cut",
        KeyShortcut("c"): "Copy",
        KeyShortcut("v"): "Paste",
        KeyShortcut("v", [.option, .shift, .command]): "Paste and Match Style",
        KeyShortcut("a"): "Select All",
        KeyShortcut("m"): "Minimize",
        KeyShortcut("`"): "switching windows",
        KeyShortcut(.space, [.control, .command]): "Emoji & Symbols",
        KeyShortcut(.tab, .control): "switching tabs",
        KeyShortcut(.tab, [.control, .shift]): "switching tabs",
        KeyShortcut(.tab, .command): "switching apps",
    ]
}

public extension ShortcutMap {
    /// "Show Reader (⇧⌘R)", or just the title when the command has no shortcut. For tooltips.
    func hint(_ title: String, for action: ShortcutAction) -> String {
        shortcut(for: action).map { "\(title) (\($0.displayString))" } ?? title
    }

    /// "⇧⌘R", or nil when the command has no shortcut.
    func keys(for action: ShortcutAction) -> String? { shortcut(for: action)?.displayString }
}
