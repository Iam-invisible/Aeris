import SwiftUI

// Wisp's text fields, search field and stepper: a soft fill with a hairline edge that turns to the window's tint
// while you type, instead of macOS's bezel and blue focus ring.

/// Draws a `TextField` or `SecureField` as Wisp's field. Pass `isFocused` when the field already has its own
/// `.focused(_:)` binding; otherwise the modifier tracks focus itself.
public struct WispFieldModifier: ViewModifier {
    let externalFocus: Bool?
    @FocusState private var focused: Bool
    @Environment(\.controlSize) private var controlSize
    @Environment(\.isEnabled) private var isEnabled

    public init(isFocused: Bool? = nil) {
        externalFocus = isFocused
    }

    public func body(content: Content) -> some View {
        let height: CGFloat = controlSize == .small || controlSize == .mini ? 24 : controlSize == .large ? 34 : 28
        let shape = RoundedRectangle(cornerRadius: height * 0.29, style: .continuous)
        let isFocused = externalFocus ?? focused
        Group {
            if externalFocus == nil {
                content.focused($focused)
            } else {
                content
            }
        }
        .textFieldStyle(.plain)
        .foregroundStyle(.primary)
        .font(.system(size: controlSize == .small || controlSize == .mini ? 12 : 13))
        .padding(.horizontal, 9)
        .frame(minHeight: height)
        .background(shape.fill(Color.primary.opacity(isFocused ? 0.025 : 0.055)))
        .overlay(shape.strokeBorder(isFocused ? AnyShapeStyle(TintShapeStyle.tint.opacity(0.7))
                                              : AnyShapeStyle(Color.primary.opacity(0.1)),
                                    lineWidth: isFocused ? 1.5 : 1))
        .opacity(isEnabled ? 1 : 0.5)
    }
}

public extension View {
    /// Wisp's text field look (soft fill, tinted edge while typing). Use on `TextField` and `SecureField`.
    func wispField(isFocused: Bool? = nil) -> some View {
        modifier(WispFieldModifier(isFocused: isFocused))
    }
}

/// A search field: a magnifying glass, the text and a clear button, on a soft fill with no bezel. Escape clears
/// it while it has text.
public struct WispSearchField: View {
    let prompt: String
    @Binding var text: String
    let onSubmit: () -> Void
    @FocusState private var focused: Bool

    public init(_ prompt: String = "Search", text: Binding<String>, onSubmit: @escaping () -> Void = {}) {
        self.prompt = prompt
        _text = text
        self.onSubmit = onSubmit
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
                .onSubmit(onSubmit)
                .onKeyPress(.escape) {
                    guard !text.isEmpty else { return .ignored }
                    text = ""
                    return .handled
                }
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 28)
        .background(shape.fill(Color.primary.opacity(focused ? 0.03 : 0.05)))
        .overlay(shape.strokeBorder(focused ? AnyShapeStyle(TintShapeStyle.tint.opacity(0.6))
                                            : AnyShapeStyle(Color.clear), lineWidth: 1.5))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(prompt)
    }
}

/// A number you nudge up or down: − and + around the value in a soft pill. Arrow keys adjust it when focused;
/// VoiceOver sees a stepper.
public struct WispStepper: View {
    let label: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    let step: Int
    let format: (Int) -> String

    public init(_ label: String, value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1,
                format: @escaping (Int) -> String = { "\($0)" }) {
        self.label = label
        _value = value
        self.range = range
        self.step = step
        self.format = format
    }

    public var body: some View {
        HStack(spacing: 12) {
            WispLabelStack { Text(label) }
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                nudge(-step, symbol: "minus")
                Text(format(value))
                    .font(.system(size: 12.5, weight: .medium).monospacedDigit())
                    .frame(minWidth: 34)
                    .contentTransition(.numericText())
                nudge(step, symbol: "plus")
            }
            .frame(height: 24)
            .background(Capsule().fill(Color.primary.opacity(0.06)))
            .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08)))
        }
        .accessibilityRepresentation {
            Stepper(label, value: $value, in: range, step: step)
        }
    }

    private func nudge(_ delta: Int, symbol: String) -> some View {
        let next = value + delta
        return Button { value = min(max(next, range.lowerBound), range.upperBound) } label: {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
                .overlay(WispFocusRing(Circle()).padding(3))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.primary.opacity(range.contains(next) ? 0.75 : 0.2))
        .disabled(!range.contains(next))
    }
}
