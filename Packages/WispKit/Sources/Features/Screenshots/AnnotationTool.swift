/// The marking tools in the annotation editor. Kept as plain data so the toolbar, the keyboard
/// shortcuts and the canvas all agree on one list.
public enum AnnotationTool: String, CaseIterable, Sendable, Identifiable {
    case pen, highlighter, arrow, rectangle, text

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .pen: "Pen"
        case .highlighter: "Highlighter"
        case .arrow: "Arrow"
        case .rectangle: "Rectangle"
        case .text: "Text"
        }
    }

    public var systemImage: String {
        switch self {
        case .pen: "pencil"
        case .highlighter: "highlighter"
        case .arrow: "arrow.up.right"
        case .rectangle: "rectangle"
        case .text: "textformat"
        }
    }

    /// The single key (no modifiers) that picks this tool.
    public var shortcutKey: Character {
        switch self {
        case .pen: "p"
        case .highlighter: "h"
        case .arrow: "a"
        case .rectangle: "r"
        case .text: "t"
        }
    }

    /// The tool for a typed key, if any.
    public static func forKey(_ key: String) -> AnnotationTool? {
        guard let first = key.lowercased().first, key.count == 1 else { return nil }
        return allCases.first { $0.shortcutKey == first }
    }
}
