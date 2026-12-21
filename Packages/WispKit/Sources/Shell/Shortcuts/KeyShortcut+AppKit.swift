import AppKit
import BrowserCore

/// Turns BrowserCore's `KeyShortcut` into a menu item's key equivalent, and a key press back into one.
extension KeyShortcut {
    var keyEquivalent: String {
        guard let named = namedKey else { return key }
        return String(Character(UnicodeScalar(Self.character(for: named))!))
    }

    var modifierFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers.contains(.command) { flags.insert(.command) }
        if modifiers.contains(.shift) { flags.insert(.shift) }
        if modifiers.contains(.option) { flags.insert(.option) }
        if modifiers.contains(.control) { flags.insert(.control) }
        if namedKey?.isFunctionKey == true { flags.insert(.function) }
        return flags
    }

    /// The shortcut a key press makes, or nil for a lone modifier or a key we can't name.
    init?(event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var modifiers: Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        if let named = Self.namedKeys[event.keyCode] {
            self.init(named, modifiers)
            return
        }
        // The key as typed without modifiers, so ⇧⌘] reads as "]" and ⌥⌘N as "n".
        guard let typed = event.characters(byApplyingModifiers: []), typed.count == 1,
              let scalar = typed.unicodeScalars.first, !CharacterSet.controlCharacters.contains(scalar),
              scalar.value < 0xF700 else { return nil }
        self.init(typed, modifiers)
    }

    private static func character(for key: NamedKey) -> Int {
        switch key {
        case .left: NSLeftArrowFunctionKey
        case .right: NSRightArrowFunctionKey
        case .up: NSUpArrowFunctionKey
        case .down: NSDownArrowFunctionKey
        case .delete: NSBackspaceCharacter
        case .forwardDelete: NSDeleteFunctionKey
        case .return: NSCarriageReturnCharacter
        case .tab: NSTabCharacter
        case .escape: 0x1B
        case .space: 0x20
        case .home: NSHomeFunctionKey
        case .end: NSEndFunctionKey
        case .pageUp: NSPageUpFunctionKey
        case .pageDown: NSPageDownFunctionKey
        case .f1: NSF1FunctionKey
        case .f2: NSF2FunctionKey
        case .f3: NSF3FunctionKey
        case .f4: NSF4FunctionKey
        case .f5: NSF5FunctionKey
        case .f6: NSF6FunctionKey
        case .f7: NSF7FunctionKey
        case .f8: NSF8FunctionKey
        case .f9: NSF9FunctionKey
        case .f10: NSF10FunctionKey
        case .f11: NSF11FunctionKey
        case .f12: NSF12FunctionKey
        }
    }

    /// Virtual key codes (Carbon `kVK_…`) of keys that aren't characters.
    private static let namedKeys: [UInt16: NamedKey] = [
        123: .left, 124: .right, 125: .down, 126: .up, 51: .delete, 117: .forwardDelete, 36: .return, 76: .return,
        48: .tab, 53: .escape, 49: .space, 115: .home, 119: .end, 116: .pageUp, 121: .pageDown,
        122: .f1, 120: .f2, 99: .f3, 118: .f4, 96: .f5, 97: .f6, 98: .f7, 100: .f8, 101: .f9, 109: .f10,
        103: .f11, 111: .f12,
    ]
}
