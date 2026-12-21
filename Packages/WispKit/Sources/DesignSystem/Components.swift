import CoreGraphics
import SwiftUI

/// A small borderless toolbar button with a hover highlight.
public struct IconButton: View {
    private enum Glyph { case symbol(String), wisp(WispIcon) }
    private let glyph: Glyph
    let help: String
    let size: CGFloat
    let isEnabled: Bool
    let action: () -> Void
    @State private var hovering = false

    public init(_ systemName: String, help: String, size: CGFloat = 28, isEnabled: Bool = true,
                action: @escaping () -> Void) {
        self.glyph = .symbol(systemName)
        self.help = help
        self.size = size
        self.isEnabled = isEnabled
        self.action = action
    }

    /// A button with one of Wisp's own icons.
    public init(_ icon: WispIcon, help: String, size: CGFloat = 28, isEnabled: Bool = true,
                action: @escaping () -> Void) {
        self.glyph = .wisp(icon)
        self.help = help
        self.size = size
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Group {
                switch glyph {
                case .symbol(let name): Image(systemName: name).font(.system(size: 13, weight: .medium))
                case .wisp(let icon): WispIconView(icon, size: 15)
                }
            }
                .frame(width: size, height: size)
                .contentShape(Rectangle())
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.primary.opacity(hovering && isEnabled ? 0.06 : 0))
                )
        }
        .buttonStyle(.plain)
        // Quiet at rest, firm under the pointer, so the chrome recedes until you reach for it.
        .foregroundStyle(isEnabled ? Color.primary.opacity(hovering ? 0.85 : 0.55) : Color.primary.opacity(0.2))
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}

/// A site icon, falling back to a globe.
public struct FaviconView: View {
    let image: CGImage?
    let size: CGFloat

    public init(image: CGImage?, size: CGFloat = 16) {
        self.image = image
        self.size = size
    }

    public var body: some View {
        Group {
            if let image {
                Image(decorative: image, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "globe")
                    .font(.system(size: size * 0.8, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
    }
}
