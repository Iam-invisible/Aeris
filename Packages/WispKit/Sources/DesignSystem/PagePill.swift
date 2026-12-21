import SwiftUI

/// The look of every short note Wisp floats over a web page ("Continue from 40%", "Put back what you typed?",
/// "Focusing · 18:42"): a near-black capsule with white text, a faint light ring and a soft shadow.
///
/// Why: a page can be any color, so glass chips took on the page's colors and were easy to miss. It's always
/// near-black (not `WispPalette.ink`, which turns white in dark mode) because the pill sits on the page, not on
/// Wisp: most pages are light even when Wisp is dark, and a white pill vanished on them. The ring keeps it
/// visible on dark pages. One shape for all of them keeps the page calm. Draws nothing until used.
public struct WispPagePill: ViewModifier {
    var leading: CGFloat
    var trailing: CGFloat
    var height: CGFloat

    public func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .padding(.leading, leading)
            .padding(.trailing, trailing)
            .frame(height: height)
            .background(Capsule(style: .continuous).fill(WispPalette.night))
            .overlay(Capsule(style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 1))
            .environment(\.colorScheme, .dark)
            .wispShadow(radius: 14, y: 5, opacity: 0.28)
    }
}

public extension View {
    /// Lays this row out as a floating dark pill over the page. See `WispPagePill`.
    func wispPagePill(leading: CGFloat = 14, trailing: CGFloat = 10, height: CGFloat = 34) -> some View {
        modifier(WispPagePill(leading: leading, trailing: trailing, height: height))
    }
}

/// The action inside a page pill ("Put back", "Show original"): a lighter capsule on the dark pill.
public struct WispPillActionButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispPillActionLabel(configuration: configuration)
    }
}

private struct WispPillActionLabel: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 24)
            .background(Capsule().fill(Color.white.opacity(hovering ? 0.26 : 0.16)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

public extension ButtonStyle where Self == WispPillActionButtonStyle {
    static var wispPillAction: WispPillActionButtonStyle { WispPillActionButtonStyle() }
}

/// The ✕ at the end of a page pill.
public struct WispPillCloseButton: View {
    let help: String
    let action: () -> Void
    @State private var hovering = false

    public init(help: String, action: @escaping () -> Void) {
        self.help = help
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(hovering ? 0.95 : 0.6)
        .onHover { hovering = $0 }
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}
