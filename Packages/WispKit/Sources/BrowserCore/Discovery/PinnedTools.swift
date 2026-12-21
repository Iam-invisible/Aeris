import Foundation

public extension WispTool {
    /// Whether it can be pinned to the Tools menu. The ones that are always in it can't.
    var canBePinned: Bool { self != .panic && self != .settings && self != .tabOverview }
}

/// Tools the user pinned: first in the Tools menu, in every Space.
///
/// Why: the menu picks its tools by what a Space is for, and that guess can't fit everyone. Pins settle it for good.
public extension BrowserSettings {
    /// More than this would leave no room for the Space's own tools, and make the menu too tall for a small window.
    static let mostPinnedTools = 8

    func isPinned(_ tool: WispTool) -> Bool { pinnedTools.contains(tool) }

    /// Whether another tool fits. Pins of tools that are off now still count: they come back with the tool.
    var canPinMoreTools: Bool { pinnedTools.count < Self.mostPinnedTools }

    /// Pins a tool after the ones already pinned, or unpins it. Nothing changes when there's no room.
    mutating func togglePin(_ tool: WispTool) {
        if let index = pinnedTools.firstIndex(of: tool) {
            pinnedTools.remove(at: index)
        } else if tool.canBePinned, canPinMoreTools {
            pinnedTools.append(tool)
        }
    }
}
