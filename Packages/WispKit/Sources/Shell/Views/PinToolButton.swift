import BrowserCore
import DesignSystem
import SwiftUI

/// The small pin on a tool's row, in the Tools menu and the "/" list: click to keep the tool at the top of the
/// Tools menu, click again to let it go. It shows while the row is pointed at (or lit), and stays on pinned ones.
///
/// Why a button and not a right-click menu: you see it when you point at a tool, so nobody has to be told about it.
struct PinToolButton: View {
    let model: BrowserWindowModel
    let tool: WispTool
    let isRevealed: Bool
    @State private var hovering = false
    @Environment(\.wispMotion) private var motion

    static let width: CGFloat = 22

    var body: some View {
        let settings = model.settings.settings
        let isPinned = settings.isPinned(tool)
        let hasRoom = isPinned || settings.canPinMoreTools
        let isVisible = tool.canBePinned && (isRevealed || isPinned)
        Button {
            withMotion(motion) { model.settings.update { $0.togglePin(tool) } }
        } label: {
            Image(systemName: isPinned ? (hovering ? "pin.slash" : "pin.fill") : "pin")
                .font(.system(size: 10.5, weight: .medium))
                // Explicit ink, like the rows: semantic colors change on the lit silver.
                .foregroundStyle(WispPalette.ink.opacity(hovering && hasRoom ? 0.9 : hasRoom ? 0.5 : 0.25))
                .frame(width: Self.width, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!hasRoom)
        .onHover { hovering = $0 }
        .wispHelp(isPinned ? "Unpin" : hasRoom ? "Pin to the Tools menu"
            : "You've pinned \(BrowserSettings.mostPinnedTools) tools, the most that fit. Unpin one first.")
        .accessibilityLabel(isPinned ? "Unpin \(tool.title)" : "Pin \(tool.title) to the Tools menu")
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
    }
}
