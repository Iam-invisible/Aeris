import SwiftUI

// Wisp's own small controls for its pop-ups and panels: a switch, a segmented picker, a slider and a quiet text
// button. They follow the window's tint (the Space's accent), the motion setting and Reduce Motion, so the
// floating cards don't fall back to macOS's blue-and-gray controls.

/// An on/off switch: a slim capsule in the window's tint with a white knob.
public struct WispSwitch: View {
    @Binding var isOn: Bool
    let label: String

    /// `label` is for VoiceOver; show your own text next to the switch.
    public init(_ label: String, isOn: Binding<Bool>) {
        self.label = label
        _isOn = isOn
    }

    public var body: some View {
        WispSwitchKnob(isOn: $isOn)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(isOn ? "On" : "Off")
            .accessibilityAddTraits(.isToggle)
            .accessibilityAction { isOn.toggle() }
    }
}

/// A few choices side by side in a soft track; the chosen one sits on a raised pill that slides between them.
public struct WispSegmentedPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String
    @Namespace private var pill
    @Environment(\.wispMotion) private var motion
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    public init(selection: Binding<Value>, options: [Value], title: @escaping (Value) -> String) {
        _selection = selection
        self.options = options
        self.title = title
    }

    public var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { withMotion(motion) { selection = option } } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .background {
                            if isSelected {
                                // The chosen option is a pill: ink or white, pale sage in a dark Sage window.
                                Capsule()
                                    .fill(WispSage.pill(scheme, sage: sage).fill)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
                        }
                        .overlay(WispFocusRing(Capsule()))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(isSelected ? WispSage.pill(scheme, sage: sage).text : Color.secondary)
                .accessibilityLabel(title(option))
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background {
            let track = RoundedRectangle(cornerRadius: 14, style: .continuous)
            if sage {
                track.fill(WispSage.card(scheme)).overlay(track.strokeBorder(WispSage.edge(scheme)))
            } else {
                track.fill(Color.primary.opacity(0.05)).overlay(track.strokeBorder(Color.primary.opacity(0.06)))
            }
        }
    }
}

/// A level from 0 to 1: a thin track filled in the window's tint, with a white knob. Click or drag anywhere on it;
/// VoiceOver adjusts it in steps of 5%.
public struct WispSlider: View {
    @Binding var value: Double
    let label: String
    let onEditingChanged: (Bool) -> Void
    @State private var dragging = false
    @State private var hovering = false

    public init(_ label: String, value: Binding<Double>, onEditingChanged: @escaping (Bool) -> Void = { _ in }) {
        self.label = label
        _value = value
        self.onEditingChanged = onEditingChanged
    }

    public var body: some View {
        GeometryReader { geo in
            let width = max(geo.size.width, 1)
            let knob: CGFloat = dragging || hovering ? 14 : 12
            let x = CGFloat(min(max(value, 0), 1)) * width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.12)).frame(height: 4)
                Capsule().fill(.tint).frame(width: max(4, x), height: 4)
                Circle()
                    .fill(Color.white)
                    .shadow(color: .black.opacity(0.25), radius: 1.5, y: 0.5)
                    .frame(width: knob, height: knob)
                    .offset(x: min(max(x - knob / 2, 0), width - knob))
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if !dragging {
                        dragging = true
                        onEditingChanged(true)
                    }
                    value = Double(min(max(drag.location.x / width, 0), 1))
                }
                .onEnded { _ in
                    dragging = false
                    onEditingChanged(false)
                })
        }
        .frame(height: 18)
        .onHover { hovering = $0 }
        .overlay(WispFocusRing(Capsule()).padding(.vertical, 3))
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { nudge(-0.05); return .handled }
        .onKeyPress(.rightArrow) { nudge(0.05); return .handled }
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            nudge(direction == .increment ? 0.05 : -0.05)
        }
    }

    private func nudge(_ step: Double) {
        value = min(max(value + step, 0), 1)
        onEditingChanged(false)
    }
}

/// A quiet text button for secondary actions in pop-ups ("More settings…", "Reset"): gray, firmer under the
/// pointer, never blue.
public struct WispTextButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispTextButtonLabel(configuration: configuration)
    }
}

private struct WispTextButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .foregroundStyle(Color.primary.opacity(!isEnabled ? 0.25 : hovering ? 0.9 : 0.55))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

public extension ButtonStyle where Self == WispTextButtonStyle {
    static var wispText: WispTextButtonStyle { WispTextButtonStyle() }
}

/// A small capsule button for a pop-up's main action ("Turn On Shields"): a soft fill, firmer under the pointer.
public struct WispPillButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        WispPillButtonLabel(configuration: configuration)
    }
}

private struct WispPillButtonLabel: View {
    let configuration: ButtonStyleConfiguration
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 11)
            .frame(height: 24)
            .background(Capsule().fill(Color.primary.opacity(hovering && isEnabled ? 0.13 : 0.08)))
            .foregroundStyle(Color.primary.opacity(isEnabled ? 0.9 : 0.3))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .contentShape(Capsule())
            .onHover { hovering = $0 }
    }
}

public extension ButtonStyle where Self == WispPillButtonStyle {
    static var wispPill: WispPillButtonStyle { WispPillButtonStyle() }
}

/// A thin rule between groups in Wisp's cards, fainter than macOS's divider. `.vertical` stands between items in
/// a row (a toolbar's groups).
public struct WispDivider: View {
    let axis: Axis

    public init(_ axis: Axis = .horizontal) {
        self.axis = axis
    }

    public var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(width: axis == .vertical ? 1 : nil, height: axis == .horizontal ? 1 : nil)
            .accessibilityHidden(true)
    }
}

/// A short list of choices stacked, each with a round mark that fills in the window's tint when chosen. For a
/// few options worth reading side by side (setup's search engine), where a menu would hide them.
public struct WispRadioGroup<Value: Hashable>: View {
    let label: String
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String
    @Environment(\.wispMotion) private var motion

    /// `label` is for VoiceOver; show your own heading above it.
    public init(_ label: String, selection: Binding<Value>, options: [Value], title: @escaping (Value) -> String) {
        self.label = label
        _selection = selection
        self.options = options
        self.title = title
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { option in
                let isSelected = option == selection
                Button { withMotion(motion) { selection = option } } label: {
                    HStack(spacing: 8) {
                        ZStack {
                            Circle().strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.3), lineWidth: 1)
                            Circle().fill(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.04)))
                            if isSelected { Circle().fill(Color.white).frame(width: 6, height: 6) }
                        }
                        .frame(width: 15, height: 15)
                        .overlay(WispFocusRing(Circle()))
                        Text(title(option)).font(.system(size: 13))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? [.isSelected] : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
