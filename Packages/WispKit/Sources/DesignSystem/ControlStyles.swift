import SwiftUI

// Wisp's styles for SwiftUI's own controls: switches and checkboxes (`Toggle`), buttons, progress and the keyboard
// focus ring. Set once on a window's root with `.wispControls()`, so a plain `Toggle` or `ProgressView` anywhere in
// Wisp's UI draws as Wisp's, in the window's tint, instead of macOS's blue.

// MARK: - Focus ring

/// Wisp's keyboard focus ring: a soft ring in the window's tint around a control that has keyboard focus (Full
/// Keyboard Access, or Tab through a sheet). Put it inside a control's label; it reads the focus of the nearest
/// focusable control around it. macOS's own ring is turned off by `.wispControls()`.
public struct WispFocusRing<S: InsettableShape>: View {
    let shape: S
    @Environment(\.isFocused) private var isFocused

    public init(_ shape: S) {
        self.shape = shape
    }

    public var body: some View {
        shape
            .strokeBorder(.tint, lineWidth: 2)
            .padding(-3)
            .opacity(isFocused ? 0.55 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Toggles

/// A `Toggle` as a settings row: its label (a title, and a secondary line if it has a second `Text`) on the
/// leading side and a `WispSwitch` on the trailing side.
public struct WispSwitchToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .center, spacing: 12) {
            WispLabelStack { configuration.label }
            Spacer(minLength: 0)
            WispSwitchKnob(isOn: configuration.$isOn)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
    }
}

/// A `Toggle` as a check box: a small rounded square, filled in the window's tint with a check when on, before
/// its label. The whole row is clickable.
public struct WispCheckboxToggleStyle: ToggleStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispCheckboxRow(configuration: configuration)
    }
}

private struct WispCheckboxRow: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.wispMotion) private var motion
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovering = false

    var body: some View {
        Button { withMotion(motion) { configuration.isOn.toggle() } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                WispCheckbox(isOn: configuration.isOn, hovering: hovering)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                WispLabelStack { configuration.label }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.45)
        .onHover { hovering = $0 }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox)
        }
    }
}

/// The check box itself, for rows that draw their own (a list of tabs to pick).
public struct WispCheckbox: View {
    let isOn: Bool
    let hovering: Bool

    public init(isOn: Bool, hovering: Bool = false) {
        self.isOn = isOn
        self.hovering = hovering
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 4.5, style: .continuous)
        ZStack {
            shape.fill(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(hovering ? 0.1 : 0.05)))
            shape.strokeBorder(Color.primary.opacity(isOn ? 0 : 0.28), lineWidth: 1)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 9, weight: .heavy))
                    .foregroundStyle(.white)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: 15, height: 15)
        .overlay(WispFocusRing(shape))
    }
}

/// The switch part of `WispSwitch`, as a button that flips `isOn`.
struct WispSwitchKnob: View {
    @Binding var isOn: Bool
    @Environment(\.wispMotion) private var motion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { withMotion(motion) { isOn.toggle() } } label: {
            Capsule()
                .fill(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.16)))
                .frame(width: 30, height: 18)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.5)
                        .padding(2)
                }
                .overlay(WispFocusRing(Capsule()))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
    }
}

/// A label made of one or more views stacked: the first is the title, the rest a smaller secondary line, like
/// macOS's grouped forms do for a `Toggle` or `LabeledContent` with two `Text`s.
public struct WispLabelStack<Content: View>: View {
    let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Group(subviews: content) { subviews in
                ForEach(subviews.indices, id: \.self) { index in
                    if index == subviews.startIndex {
                        subviews[index]
                            .font(.system(size: 13))
                    } else {
                        subviews[index]
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

public extension ToggleStyle where Self == WispSwitchToggleStyle {
    /// Wisp's switch row. The default for every `Toggle` under `.wispControls()`.
    static var wisp: WispSwitchToggleStyle { WispSwitchToggleStyle() }
}

public extension ToggleStyle where Self == WispCheckboxToggleStyle {
    /// Wisp's check box.
    static var wispCheckbox: WispCheckboxToggleStyle { WispCheckboxToggleStyle() }
}

// MARK: - Buttons

/// Wisp's buttons: `.wispPrimary` (filled in the window's tint, for a sheet's main action), `.wispSecondary` (a
/// soft fill, the default under `.wispControls()`), `.wispDestructive` (red text on a soft fill) and `.wispLink`
/// (green text, `WispPalette.link`). All follow `controlSize` (`.small` and `.large`), hover, press and Wisp's focus ring.
public struct WispButtonStyle: ButtonStyle {
    public enum Kind: Sendable { case primary, secondary, destructive, link }
    let kind: Kind

    public init(_ kind: Kind) {
        self.kind = kind
    }

    public func makeBody(configuration: Configuration) -> some View {
        WispButtonLabel(configuration: configuration, kind: kind)
    }
}

private struct WispButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    let kind: WispButtonStyle.Kind
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.controlSize) private var controlSize
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    private var height: CGFloat {
        switch controlSize {
        case .mini: 18
        case .small: 22
        case .large, .extraLarge: 34
        default: 26
        }
    }

    private var fontSize: CGFloat {
        switch controlSize {
        case .mini: 10.5
        case .small: 11.5
        case .large, .extraLarge: 14
        default: 12.5
        }
    }

    var body: some View {
        // Wisp's buttons are Sage's pills in every Space (DECISIONS.md "Sage's type everywhere").
        let shape = RoundedRectangle(cornerRadius: height / 2, style: .continuous)
        if kind == .link {
            configuration.label
                .font(.system(size: fontSize, weight: .medium))
                .foregroundStyle(WispPalette.link)
                .underline(hovering && isEnabled)
                .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
                .contentShape(Rectangle())
                .onHover { hovering = $0 }
                .overlay(WispFocusRing(shape))
        } else {
            configuration.label
                .font(.system(size: fontSize, weight: kind == .primary ? .semibold : .medium))
                .lineLimit(1)
                .padding(.horizontal, height * 0.48)
                .frame(minHeight: height)
                .foregroundStyle(foreground)
                .background(shape.fill(fill))
                .overlay(shape.strokeBorder(Color.primary.opacity(kind == .primary ? 0 : 0.08)))
                .overlay {
                    if kind == .primary, hovering, isEnabled { shape.fill(Color.white.opacity(0.1)) }
                }
                .opacity(isEnabled ? 1 : 0.45)
                .scaleEffect(configuration.isPressed ? 0.98 : 1)
                .opacity(configuration.isPressed ? 0.85 : 1)
                .contentShape(shape)
                .onHover { hovering = $0 }
                .overlay(WispFocusRing(shape))
        }
    }

    private var foreground: AnyShapeStyle {
        switch kind {
        case .primary: AnyShapeStyle(sage ? WispSage.pill(scheme).text : Color.white)
        case .destructive: AnyShapeStyle(Color.red)
        default: AnyShapeStyle(Color.primary.opacity(0.88))
        }
    }

    private var fill: AnyShapeStyle {
        switch kind {
        case .primary: sage ? AnyShapeStyle(WispSage.pill(scheme).fill) : AnyShapeStyle(.tint)
        case .destructive: AnyShapeStyle(Color.red.opacity(hovering && isEnabled ? 0.14 : 0.08))
        default: AnyShapeStyle(Color.primary.opacity(hovering && isEnabled ? 0.11 : 0.065))
        }
    }
}

public extension ButtonStyle where Self == WispButtonStyle {
    /// Filled in the window's tint: a sheet's or card's main action.
    static var wispPrimary: WispButtonStyle { WispButtonStyle(.primary) }
    /// A soft fill: everyday buttons. The default under `.wispControls()`.
    static var wispSecondary: WispButtonStyle { WispButtonStyle(.secondary) }
    /// Red text on a soft fill: Delete, Remove, Clear.
    static var wispDestructive: WispButtonStyle { WispButtonStyle(.destructive) }
    /// Green text (`WispPalette.link`), underlined under the pointer: links and "Learn more".
    static var wispLink: WispButtonStyle { WispButtonStyle(.link) }
}

// MARK: - Progress

/// `ProgressView` in Wisp's look: a thin capsule bar in the window's tint when it knows how far along it is, and
/// small turning wind lines when it doesn't (instead of macOS's gray spinner). `controlSize` sizes both.
public struct WispProgressViewStyle: ProgressViewStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            configuration.label
                .font(.system(size: 12))
            if let fraction = configuration.fractionCompleted {
                WispProgressBar(value: fraction)
            } else {
                WispSpinner()
            }
            configuration.currentValueLabel
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
        }
    }
}

public extension ProgressViewStyle where Self == WispProgressViewStyle {
    static var wisp: WispProgressViewStyle { WispProgressViewStyle() }
}

/// A thin progress bar in the window's tint.
public struct WispProgressBar: View {
    let value: Double
    let label: String
    @Environment(\.wispMotion) private var motion

    public init(value: Double, label: String = "Progress") {
        self.value = value
        self.label = label
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(.tint)
                    .frame(width: max(4, geo.size.width * min(max(value, 0), 1)))
                    .animation(motion.animation, value: value)
            }
        }
        .frame(height: 4)
        .frame(minWidth: 40)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((min(max(value, 0), 1) * 100).rounded())) percent")
    }
}

/// A small ring that fills in the window's tint (a download, a countdown).
public struct WispProgressRing: View {
    let value: Double
    let lineWidth: CGFloat
    let label: String
    @Environment(\.wispMotion) private var motion

    public init(value: Double, lineWidth: CGFloat = 2.5, label: String = "Progress") {
        self.value = value
        self.lineWidth = lineWidth
        self.label = label
    }

    public var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(value, 0), 1))
                .stroke(.tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(motion.animation, value: value)
        }
        .padding(lineWidth / 2)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((min(max(value, 0), 1) * 100).rounded())) percent")
    }
}

/// "Working on it" without a known end: three short wind lines drifting, in place of macOS's spinner. Sized by
/// `controlSize`; still (half lit) with motion off or Reduce Motion on.
public struct WispSpinner: View {
    @Environment(\.controlSize) private var controlSize
    @Environment(\.wispMotion) private var motion

    public init() {}

    public var body: some View {
        let size: CGFloat = switch controlSize {
        case .mini: 10
        case .small: 14
        case .large, .extraLarge: 28
        default: 18
        }
        let moving = motion.allowsAmbientMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { context in
            let time = moving ? context.date.timeIntervalSinceReferenceDate : 0
            Canvas { canvas, area in
                let rows = 3
                for row in 0..<rows {
                    let y = area.height * (CGFloat(row) + 0.5) / CGFloat(rows)
                    let phase = (time * 0.9 + Double(row) * 0.27).truncatingRemainder(dividingBy: 1)
                    let start = area.width * CGFloat(moving ? phase : 0.2) - area.width * 0.45
                    let length = area.width * (row == 1 ? 0.75 : 0.55)
                    let x0 = max(0, start), x1 = min(area.width, start + length)
                    guard x1 > x0 else { continue }
                    var path = Path()
                    path.move(to: CGPoint(x: x0, y: y))
                    path.addLine(to: CGPoint(x: x1, y: y))
                    canvas.stroke(path, with: .foreground,
                                  style: StrokeStyle(lineWidth: max(1.2, area.height / 9), lineCap: .round))
                }
            }
        }
        .foregroundStyle(.tint)
        .opacity(0.85)
        .frame(width: size, height: size * 0.8)
        .accessibilityElement()
        .accessibilityLabel("Loading")
    }
}
