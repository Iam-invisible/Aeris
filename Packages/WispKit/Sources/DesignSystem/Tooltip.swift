import AppKit
import SwiftUI

/// A tooltip in Wisp's look: a small glass label under the control after the pointer rests on it, in place of
/// macOS's yellow-gray help tag. Also read by VoiceOver as the control's hint.
///
/// Why: `.help` shows AppKit's tooltip window, which looks like another app's. This one is drawn in the window by
/// `.wispControls()`; in a window without that host it falls back to `.help`.
public extension View {
    func wispHelp(_ text: String) -> some View {
        modifier(WispHelpModifier(text: text))
    }
}

public extension EnvironmentValues {
    /// True under `.wispControls()`, which draws Wisp's tooltips.
    @Entry var wispTooltipHost = false
}

struct WispTooltipItem {
    let text: String
    let anchor: Anchor<CGRect>
}

struct WispTooltipKey: PreferenceKey {
    static var defaultValue: [WispTooltipItem] { [] }

    static func reduce(value: inout [WispTooltipItem], nextValue: () -> [WispTooltipItem]) {
        value += nextValue()
    }
}

struct WispHelpModifier: ViewModifier {
    let text: String
    @Environment(\.wispTooltipHost) private var hosted
    @State private var showing = false
    @State private var pending: Task<Void, Never>?
    @State private var clickMonitor: Any?

    func body(content: Content) -> some View {
        if hosted {
            content
                .onHover { inside in
                    pending?.cancel()
                    if inside {
                        pending = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(700))
                            guard !Task.isCancelled else { return }
                            show(true)
                        }
                    } else {
                        show(false)
                    }
                }
                .onDisappear {
                    pending?.cancel()
                    show(false)
                }
                .anchorPreference(key: WispTooltipKey.self, value: .bounds) { anchor in
                    showing ? [WispTooltipItem(text: text, anchor: anchor)] : []
                }
                .accessibilityHint(text)
        } else {
            content.help(text)
        }
    }

    /// A click hides the tooltip, as macOS's does.
    private func show(_ visible: Bool) {
        showing = visible
        if visible, clickMonitor == nil {
            clickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { event in
                MainActor.assumeIsolated { show(false) }
                return event
            }
        } else if !visible, let monitor = clickMonitor {
            NSEvent.removeMonitor(monitor)
            clickMonitor = nil
        }
    }
}

struct WispTooltipHost: ViewModifier {
    func body(content: Content) -> some View {
        content
            .environment(\.wispTooltipHost, true)
            .overlayPreferenceValue(WispTooltipKey.self) { items in
                GeometryReader { proxy in
                    if let item = items.last {
                        WispTooltipBubble(text: item.text, anchor: proxy[item.anchor], bounds: proxy.size)
                    }
                }
                .allowsHitTesting(false)
            }
    }
}

struct WispTooltipBubble: View {
    let text: String
    let anchor: CGRect
    let bounds: CGSize
    @State private var size: CGSize = .zero

    var body: some View {
        WidthCap(maxWidth: 260) {
            Text(text)
                .font(.system(size: 11.5))
                .lineLimit(3)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .wispSurface(cornerRadius: 7)
        .wispShadow(radius: 6, y: 2, opacity: 0.14)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .offset(x: origin.x, y: origin.y)
        .opacity(size == .zero ? 0 : 1)
        .accessibilityHidden(true)
    }

    private var origin: CGPoint {
        let margin: CGFloat = 6
        let x = min(max(anchor.midX - size.width / 2, margin), max(margin, bounds.width - size.width - margin))
        let below = anchor.maxY + 6
        let y = below + size.height <= bounds.height - margin ? below : anchor.minY - 6 - size.height
        return CGPoint(x: x, y: max(margin, y))
    }
}

/// Hugs its content and wraps it only past `maxWidth`. `.frame(maxWidth:)` would instead stretch a short hint like
/// "Pause" to the full width, because it takes all the room it's offered up to the cap.
private struct WidthCap: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        return child.sizeThatFits(ProposedViewSize(width: min(proposal.width ?? maxWidth, maxWidth), height: nil))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
