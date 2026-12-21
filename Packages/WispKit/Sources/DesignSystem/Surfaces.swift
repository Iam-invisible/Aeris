import AppKit
import SwiftUI

/// The tinted, translucent window background behind everything.
/// Lightweight Mode swaps the behind-window blur (which the window server must keep compositing) for a flat fill.
public struct WindowBackdrop: View {
    let theme: WispTheme
    @Environment(\.wispLightweight) private var lightweight
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.wispPaper) private var paper

    public init(theme: WispTheme) {
        self.theme = theme
    }

    public var body: some View {
        if let paper {
            // Places: a flat sheet of paper, no blur (cheaper than glass, and Wisp's own look).
            paper.desk(colorScheme).ignoresSafeArea()
        } else {
            glass
        }
    }

    private var glass: some View {
        ZStack {
            if lightweight {
                Color(nsColor: .windowBackgroundColor)
            } else {
                BehindWindowBlur()
            }
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .opacity(gradientOpacity)
        }
        .ignoresSafeArea()
    }

    private var colors: [Color] {
        if colorScheme == .dark, let top = theme.darkTop, let bottom = theme.darkBottom { return [top, bottom] }
        return [theme.top, theme.bottom]
    }

    private var gradientOpacity: Double {
        if let strength = theme.strength { return colorScheme == .dark ? strength.dark : strength.light }
        return switch (lightweight, colorScheme) {
        case (true, .dark): 0.30
        case (true, _): 0.45
        case (false, .dark): 0.28
        case (false, _): 0.42
        }
    }
}

/// `NSVisualEffectView` blending with whatever is behind the window.
struct BehindWindowBlur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .followsWindowActiveState
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

/// Floating surfaces (command bar, overlays, pills): Liquid Glass on macOS 26+, a material on macOS 15,
/// and a solid color in Lightweight Mode.
public struct WispSurface: ViewModifier {
    let cornerRadius: CGFloat
    @Environment(\.wispLightweight) private var lightweight

    public func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if lightweight {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
        } else if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
        }
    }
}

/// `WispSurface` in any shape, for surfaces whose outline is part of their look (the command bar's capsule).
/// The same three looks: Liquid Glass, a material, or a solid color in Lightweight Mode.
public struct WispShapedSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.wispLightweight) private var lightweight

    public func body(content: Content) -> some View {
        if lightweight {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.1)))
        } else if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
        }
    }
}

public extension View {
    func wispSurface(cornerRadius: CGFloat = 12) -> some View {
        modifier(WispSurface(cornerRadius: cornerRadius))
    }

    /// A floating surface in a shape of its own (see `WispShapedSurface`).
    func wispSurface<S: InsettableShape>(in shape: S) -> some View {
        modifier(WispShapedSurface(shape: shape))
    }

    /// A soft shadow that disappears in Lightweight Mode.
    func wispShadow(radius: CGFloat = 8, y: CGFloat = 2, opacity: Double = 0.16) -> some View {
        modifier(WispShadow(radius: radius, y: y, opacity: opacity))
    }
}

struct WispShadow: ViewModifier {
    let radius: CGFloat
    let y: CGFloat
    let opacity: Double
    @Environment(\.wispLightweight) private var lightweight

    func body(content: Content) -> some View {
        if lightweight {
            content
        } else {
            content.shadow(color: .black.opacity(opacity), radius: radius, y: y)
        }
    }
}
