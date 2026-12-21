import AppKit
import SwiftUI

extension BrowserWindowModel {
    /// The compact sidebar draws the window buttons itself, stacked at its top, so macOS's own (side by side, too
    /// wide for the strip) stay hidden and the corner pill doesn't bring them over the strip. Not in full screen,
    /// where macOS shows its own in the menu bar it slides down.
    var stripDrawsWindowButtons: Bool {
        isSidebarCompact && !isFocusing && !isFullScreen
    }
}

/// Close, minimize and full screen as a column, for the compact sidebar (like the Search browser's strip).
/// In the usual colors while the window is in front, gray behind other windows, with their symbols when the
/// pointer is over any of them, as macOS draws its own.
///
/// Why: macOS's buttons sit side by side and AppKit lays them out again on every resize and full-screen
/// change, so they can't be stacked; three of them across don't fit the 48 pt strip. Option-click the green
/// one to zoom instead of going full screen, as with macOS's button.
struct WindowButtonsColumn: View {
    let model: BrowserWindowModel
    @State private var hovering = false
    @Environment(\.controlActiveState) private var activeState

    var body: some View {
        VStack(spacing: 7) {
            light(.close, color: Color(red: 1, green: 0.373, blue: 0.341), symbol: "xmark", label: "Close") {
                $0.performClose(nil)
            }
            light(.minimize, color: Color(red: 0.996, green: 0.737, blue: 0.180), symbol: "minus", label: "Minimize") {
                $0.miniaturize(nil)
            }
            light(.zoom, color: Color(red: 0.157, green: 0.784, blue: 0.251),
                  symbol: "arrow.up.left.and.arrow.down.right", label: "Enter full screen") { window in
                if NSEvent.modifierFlags.contains(.option) { window.zoom(nil) } else { window.toggleFullScreen(nil) }
            }
        }
        .padding(4)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private enum Kind { case close, minimize, zoom }

    private func light(_ kind: Kind, color: Color, symbol: String, label: String,
                       action: @escaping (NSWindow) -> Void) -> some View {
        let inFront = activeState != .inactive
        return Button {
            if let window = model.hostWindow { action(window) }
        } label: {
            Circle()
                .fill(inFront || hovering ? color : Color.primary.opacity(0.18))
                .overlay(Circle().strokeBorder(Color.black.opacity(inFront || hovering ? 0.12 : 0), lineWidth: 0.5))
                .overlay {
                    if hovering {
                        Image(systemName: symbol)
                            .font(.system(size: kind == .zoom ? 6 : 7, weight: .heavy))
                            .foregroundStyle(Color.black.opacity(0.55))
                    }
                }
                .frame(width: 12, height: 12)
                .contentShape(Circle().inset(by: -3))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
