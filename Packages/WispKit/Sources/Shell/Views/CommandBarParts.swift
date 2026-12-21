import AppKit
import BrowserCore
import DesignSystem
import SwiftUI
import WebEngine

/// A suggestion's picture: the site's favicon when Wisp has it, otherwise a symbol for what the row does.
///
/// Why: the rows and the bar's leading glyph show the same picture, so the glyph can mirror the row Return will
/// pick ("you're about to open GitHub", "you're about to search").
struct SuggestionIcon: View {
    let suggestion: CommandSuggestion
    let model: BrowserWindowModel

    var body: some View {
        switch suggestion {
        case .open(let url):
            favicon(url.host()) ?? symbol("globe")
        case .page(let url, _, let source):
            favicon(url.host()) ?? symbol(source == .bookmark ? "star" : "clock.arrow.circlepath")
        case .search, .searchSuggestion: symbol("magnifyingglass")
        case .bang(let bang, _):
            favicon(bang.host) ?? symbol("exclamationmark.magnifyingglass")
        case .clipboard: symbol("doc.on.clipboard")
        case .ask: symbol("sparkles")
        case .tool(let tool, _): symbol(tool.symbol)
        case .answer(let answer):
            symbol(answer.kind == .time ? "clock" : answer.kind == .currency ? "dollarsign.arrow.circlepath" : "equal")
        case .readPage(let match):
            favicon(match.url.host()) ?? symbol("text.magnifyingglass")
        case .switchToTab(let info):
            if let tab = model.tab(info.tabID), tab.favicon != nil {
                AnyView(FaviconView(image: tab.favicon, size: 16))
            } else {
                symbol("square.on.square")
            }
        }
    }

    /// Changes only when the picture does, so the bar's glyph animates when you switch from searching to opening a
    /// site, not on every letter of a search.
    static func key(for suggestion: CommandSuggestion?) -> String {
        switch suggestion {
        case nil: "idle"
        case .open(let url): "open:\(url.host() ?? "")"
        case .page(let url, _, let source): "page:\(url.host() ?? ""):\(source == .bookmark)"
        case .search, .searchSuggestion: "search"
        case .bang(let bang, _): "bang:\(bang.trigger)"
        case .clipboard: "clipboard"
        case .ask: "ask"
        case .tool(let tool, _): "tool:\(tool.symbol)"
        case .answer(let answer): "answer:\(answer.kind)"
        case .readPage(let match): "read:\(match.url.host() ?? "")"
        case .switchToTab(let info): "tab:\(info.tabID)"
        }
    }

    private func favicon(_ host: String?) -> AnyView? {
        FaviconLoader.shared.cached(host: host).map { AnyView(FaviconView(image: $0, size: 16)) }
    }

    private func symbol(_ name: String) -> AnyView {
        AnyView(Image(systemName: name))
    }
}

/// The bar's leading glyph: a magnifying glass while empty, then the picture of the row Return will pick. It swaps
/// with a small pop, so you see the bar change its mind as you type.
struct CommandBarGlyph: View {
    let suggestion: CommandSuggestion?
    let model: BrowserWindowModel
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let key = SuggestionIcon.key(for: suggestion)
        ZStack {
            Group {
                if let suggestion {
                    SuggestionIcon(suggestion: suggestion, model: model)
                } else {
                    Image(systemName: "magnifyingglass")
                }
            }
            .id(key)
            .transition(.scale(scale: 0.5).combined(with: .opacity))
        }
        .font(.system(size: 16, weight: .medium))
        .foregroundStyle(WispPalette.ink.opacity(0.55))
        .frame(width: 22, height: 22)
        .animation(motion.animation, value: key)
        .accessibilityHidden(true)
    }
}

/// The empty new-tab bar's placeholder: one line at a time, each breezing in from the left and out to the right.
/// Holds the first line still when motion is off or Reduce Motion is on.
struct CommandBarPlaceholder: View {
    let prompts: [String]
    let openedAt: Date
    let fontSize: CGFloat
    /// The one line shown when it can't take turns (motion off): all the prompts in one.
    var still = "Search, enter an address, or type / for tools"
    @Environment(\.wispMotion) private var motion

    var body: some View {
        Group {
            if motion.allowsAmbientMotion, prompts.count > 1 {
                TimelineView(.periodic(from: openedAt, by: CommandBarPrompts.interval)) { context in
                    let line = CommandBarPrompts.prompt(after: context.date.timeIntervalSince(openedAt), in: prompts)
                    ZStack(alignment: .leading) {
                        label(line)
                            .id(line)
                            .transition(.asymmetric(insertion: .breeze(from: -12), removal: .breeze(from: 12)))
                    }
                    .animation(.easeInOut(duration: 0.5), value: line)
                }
            } else {
                label(prompts.count == 1 ? prompts[0] : still)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: fontSize))
            .foregroundStyle(Color(nsColor: .placeholderTextColor))
            .lineLimit(1)
    }
}

private struct BreezeModifier: ViewModifier {
    let offset: CGFloat
    let active: Bool

    func body(content: Content) -> some View {
        content
            .offset(x: active ? offset : 0)
            .blur(radius: active ? 5 : 0)
            .opacity(active ? 0 : 1)
    }
}

extension AnyTransition {
    /// Drifts in (or out) sideways, softly blurred, like something carried on a breeze.
    static func breeze(from offset: CGFloat) -> AnyTransition {
        .modifier(active: BreezeModifier(offset: offset, active: true), identity: BreezeModifier(offset: offset, active: false))
    }
}

/// The mode you've typed your way into ("/" tools, "!yt" YouTube, "?" ask), as an ink chip at the bar's end.
struct CommandBarLeadChip: View {
    let lead: CommandBarLead

    var body: some View {
        if let label = lead.label {
            HStack(spacing: 5) {
                icon.font(.system(size: 11, weight: .semibold)).frame(width: 13, height: 13)
                Text(label).font(.system(size: 12, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(WispPalette.paper)
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Capsule().fill(WispPalette.ink))
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
        }
    }

    @ViewBuilder
    private var icon: some View {
        switch lead {
        case .none: EmptyView()
        case .tools: Image(systemName: "square.grid.2x2")
        case .ask: Image(systemName: "sparkles")
        // No favicon: dark favicons vanish on the ink chip, and the bar's leading glyph already shows it.
        case .bang: Image(systemName: "arrow.up.forward")
        }
    }
}

/// A gust of light that blows across the bar's rim, left to right, each time its mode changes.
///
/// Why: the bar is where every new tab starts, so it should feel like Wisp, not a stock search field. The sweep is
/// the brand's wind in light. It draws only while it's moving (under a second), and not at all with motion off or
/// Reduce Motion on.
struct CommandBarRim<S: InsettableShape>: View {
    let shape: S
    /// Change it to blow another gust.
    let trigger: Int
    @State private var started: Date?
    @Environment(\.wispMotion) private var motion
    @Environment(\.colorScheme) private var scheme

    private static var duration: TimeInterval { 0.95 }

    var body: some View {
        Group {
            if let started, motion.allowsAmbientMotion {
                TimelineView(.animation) { context in
                    let progress = min(1, context.date.timeIntervalSince(started) / Self.duration)
                    Canvas { canvas, size in
                        draw(in: &canvas, size: size, progress: progress)
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: trigger) {
            // Not on open (the waiting bar has its own light); only when the mode changes.
            guard trigger > 0, motion.allowsAmbientMotion else { return }
            started = .now
            try? await Task.sleep(for: .seconds(Self.duration))
            if !Task.isCancelled { started = nil }
        }
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, progress: Double) {
        // Ease out, so the gust arrives quickly and settles as it leaves.
        let eased = 1 - pow(1 - progress, 2.4)
        let center = -0.25 + eased * 1.5
        let fade = sin(progress * .pi)
        let dark = scheme == .dark
        let light = dark ? Color.white : WispPalette.silver
        let rect = CGRect(origin: .zero, size: size)
        let edge = shape.inset(by: 0.75).path(in: rect)

        // A faint breath through the inside…
        canvas.fill(shape.path(in: rect),
                    with: band(center: center, width: 0.32, color: light.opacity((dark ? 0.07 : 0.10) * fade), size: size))
        // …and a bright edge along the rim.
        canvas.stroke(edge, with: band(center: center, width: 0.16, color: light.opacity((dark ? 0.85 : 0.95) * fade), size: size),
                      lineWidth: 1.5)
    }

    /// A soft vertical band of `color`, clear on both sides, centered at `center` (0 is the left edge, 1 the right).
    private func band(center: Double, width: Double, color: Color, size: CGSize) -> GraphicsContext.Shading {
        func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }
        return .linearGradient(Gradient(stops: [
            .init(color: color.opacity(0), location: 0),
            .init(color: color.opacity(0), location: clamp(center - width)),
            .init(color: color, location: clamp(center)),
            .init(color: color.opacity(0), location: clamp(center + width)),
            .init(color: color.opacity(0), location: 1),
        ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
    }
}

/// The small Return keycap on the row Return will pick.
struct ReturnKeycap: View {
    var body: some View {
        Image(systemName: "return")
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(WispPalette.ink.opacity(0.65))
            .frame(width: 20, height: 18)
            .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(WispPalette.ink.opacity(0.08)))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(WispPalette.ink.opacity(0.12), lineWidth: 0.5))
            .accessibilityHidden(true)
    }
}

/// Where each row is, so one lit highlight can glide between rows instead of jumping.
struct SuggestionRowBounds: PreferenceKey {
    static let defaultValue: [Int: Anchor<CGRect>] = [:]

    static func reduce(value: inout [Int: Anchor<CGRect>], nextValue: () -> [Int: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}
