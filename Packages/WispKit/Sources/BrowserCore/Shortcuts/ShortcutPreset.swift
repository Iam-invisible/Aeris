import Foundation

/// A starting set of shortcuts that matches the browser you're used to. Picked in setup or Settings ▸
/// Shortcuts; your own changes (`ShortcutOverride`) sit on top of it.
public enum ShortcutPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case arc, chrome, safari

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .arc: "Arc"
        case .chrome: "Chrome"
        case .safari: "Safari"
        }
    }

    public var summary: String {
        switch self {
        case .arc: "⌘S shows the sidebar, ⌥⌘ arrows switch Spaces, Control-Tab goes back to your last tab."
        case .chrome: "⌥⌘ arrows switch tabs, ⇧⌘R reloads without the cache, Control-Tab goes to the next tab."
        case .safari: "⇧⌘L shows the sidebar, ⌥⌘L shows downloads, Control-Tab goes back to your last tab."
        }
    }

    /// What Control-Tab does with this preset.
    public var ctrlTabBehavior: CtrlTabBehavior { self == .chrome ? .inOrder : .recentlyUsed }

    /// The preset's shortcut for a command, or nil when it has none.
    public func shortcut(for action: ShortcutAction) -> KeyShortcut? {
        if let changed = differences[action] { return changed }
        return Self.arcDefaults[action]
    }

    private var differences: [ShortcutAction: KeyShortcut?] {
        switch self {
        case .arc: [:]
        case .chrome: [
            .toggleSidebar: KeyShortcut("s", [.control, .command]),
            .showAllTabs: KeyShortcut("a", [.shift, .command]),
            .reloadIgnoringCache: KeyShortcut("r", [.shift, .command]),
            .reader: KeyShortcut("r", [.option, .command]),
            .nextTab: KeyShortcut(.right, [.option, .command]),
            .previousTab: KeyShortcut(.left, [.option, .command]),
            .nextSpace: KeyShortcut(.right, [.control, .command]),
            .previousSpace: KeyShortcut(.left, [.control, .command]),
            .downloads: KeyShortcut("j", [.shift, .command]),
        ]
        case .safari: [
            .toggleSidebar: KeyShortcut("l", [.shift, .command]),
        ]
        }
    }

    /// Wisp's own layout, close to Arc's.
    private static let arcDefaults: [ShortcutAction: KeyShortcut] = [
        .showSettings: KeyShortcut(","),
        .toggleZenMode: KeyShortcut("z", [.shift, .option, .command]),
        .restoreWindow: KeyShortcut("t", [.shift, .option, .command]),
        .tabNumber1: KeyShortcut("1"), .spaceNumber1: KeyShortcut("1", .control),
        .tabNumber2: KeyShortcut("2"), .spaceNumber2: KeyShortcut("2", .control),
        .tabNumber3: KeyShortcut("3"), .spaceNumber3: KeyShortcut("3", .control),
        .tabNumber4: KeyShortcut("4"), .spaceNumber4: KeyShortcut("4", .control),
        .tabNumber5: KeyShortcut("5"), .spaceNumber5: KeyShortcut("5", .control),
        .tabNumber6: KeyShortcut("6"), .spaceNumber6: KeyShortcut("6", .control),
        .tabNumber7: KeyShortcut("7"), .spaceNumber7: KeyShortcut("7", .control),
        .tabNumber8: KeyShortcut("8"), .spaceNumber8: KeyShortcut("8", .control),
        .tabNumber9: KeyShortcut("9"), .spaceNumber9: KeyShortcut("9", .control),
        .newTab: KeyShortcut("t"),
        .newWindow: KeyShortcut("n"),
        .newPrivateWindow: KeyShortcut("n", [.shift, .command]),
        .openLocation: KeyShortcut("l"),
        .reopenClosedTab: KeyShortcut("t", [.shift, .command]),
        .openInWispWindow: KeyShortcut("o"),
        .closeTab: KeyShortcut("w"),
        .closeWindow: KeyShortcut("w", [.shift, .command]),
        .print: KeyShortcut("p"),
        // Chrome's, Edge's and Opera's "Clear browsing data", which is what Clean up is.
        .cleanUp: KeyShortcut(.delete, [.shift, .command]),
        // "P for panic". Setup offers F12 too, Opera GX's key.
        .panic: KeyShortcut("p", [.control, .command]),
        .screenshotArea: KeyShortcut("2", [.shift, .command]),
        .copyLink: KeyShortcut("c", [.shift, .command]),
        .addSelectionToNote: KeyShortcut("n", [.control, .command]),
        .find: KeyShortcut("f"),
        .findNext: KeyShortcut("g"),
        .findPrevious: KeyShortcut("g", [.shift, .command]),
        .toggleSidebar: KeyShortcut("s"),
        .showAllTabs: KeyShortcut("\\", [.shift, .command]),
        .reload: KeyShortcut("r"),
        .reloadIgnoringCache: KeyShortcut("r", [.option, .command]),
        .stop: KeyShortcut("."),
        .reader: KeyShortcut("r", [.shift, .command]),
        .focus: KeyShortcut("f", [.shift, .command]),
        .notes: KeyShortcut("n", [.option, .command]),
        .boost: KeyShortcut("b", [.option, .command]),
        .assistant: KeyShortcut("a", [.option, .command]),
        .zoomIn: KeyShortcut("="),
        .zoomOut: KeyShortcut("-"),
        .actualSize: KeyShortcut("0"),
        .fullScreen: KeyShortcut("f", [.control, .command]),
        // T for tools. ⌥⌘ so it never takes a key a page uses (⌘K, ⌘J and ⌘/ are common in web apps).
        .quickMenu: KeyShortcut("t", [.option, .command]),
        .back: KeyShortcut("["),
        .forward: KeyShortcut("]"),
        .showHistory: KeyShortcut("y"),
        .bookmark: KeyShortcut("d"),
        .addToFavorites: KeyShortcut("d", [.shift, .command]),
        .nextSpace: KeyShortcut(.right, [.option, .command]),
        .previousSpace: KeyShortcut(.left, [.option, .command]),
        .nextTab: KeyShortcut("]", [.shift, .command]),
        .previousTab: KeyShortcut("[", [.shift, .command]),
        .downloads: KeyShortcut("l", [.option, .command]),
    ]
}
