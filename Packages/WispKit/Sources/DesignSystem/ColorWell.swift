import SwiftUI

/// A color choice as a small round well that opens a Wisp card of swatches and a hex field, in place of
/// `ColorPicker` (which opens macOS's color panel, a separate system window).
///
/// Works in "#rrggbb" strings, since that's what it's used for (Boosts' page colors). Nil is "no color set".
public struct WispColorWell: View {
    let title: String
    @Binding var hex: String?
    @State private var isOpen = false

    public init(_ title: String, hex: Binding<String?>) {
        self.title = title
        _hex = hex
    }

    /// Soft neutrals first, then a light and a deep shade of each hue: enough for page text and backgrounds.
    static let palette: [String] = [
        "#ffffff", "#f5f5f4", "#e7e5e4", "#a8a29e", "#57534e", "#292524", "#1c1917", "#000000",
        "#fef3c7", "#fde68a", "#fbcfe8", "#fecdd3", "#ddd6fe", "#bfdbfe", "#bbf7d0", "#ccfbf1",
        "#b45309", "#a16207", "#be185d", "#be123c", "#6d28d9", "#1d4ed8", "#15803d", "#0f766e",
    ]

    public var body: some View {
        Button { isOpen.toggle() } label: {
            Circle()
                .fill(hex.flatMap(Self.color(hex:)) ?? Color.clear)
                .overlay {
                    if hex == nil {
                        Image(systemName: "line.diagonal")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.18)))
                .frame(width: 20, height: 20)
                .padding(2)
                .overlay(WispFocusRing(Circle()))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(hex ?? "None")
        .wispPopover(isPresented: $isOpen) {
            WispColorCard(hex: $hex)
        }
    }

    static func color(hex: String) -> Color? {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        if text.count == 3 { text = text.map { "\($0)\($0)" }.joined() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return Color(red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255,
                     blue: Double(value & 0xff) / 255)
    }
}

private struct WispColorCard: View {
    @Binding var hex: String?
    @State private var text = ""
    @FocusState private var fieldFocused: Bool

    private let columns = Array(repeating: GridItem(.fixed(22), spacing: 6), count: 8)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(WispColorWell.palette, id: \.self) { swatch in
                    let chosen = hex?.lowercased() == swatch
                    Button { hex = swatch; text = swatch } label: {
                        Circle()
                            .fill(WispColorWell.color(hex: swatch) ?? .clear)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.14)))
                            .overlay(Circle().strokeBorder(Color.primary.opacity(chosen ? 0.8 : 0), lineWidth: 1.5)
                                .padding(-3))
                            .frame(width: 22, height: 22)
                            .overlay(WispFocusRing(Circle()).padding(-3))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(swatch)
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                }
            }
            HStack(spacing: 8) {
                TextField("Hex", text: $text, prompt: Text("#1d4ed8"))
                    .focused($fieldFocused)
                    .wispField(isFocused: fieldFocused)
                    .controlSize(.small)
                    .frame(width: 110)
                    .onSubmit(apply)
                Spacer(minLength: 0)
                Button("None") { hex = nil; text = "" }
                    .buttonStyle(.wispLink)
                    .disabled(hex == nil)
            }
        }
        .padding(12)
        .onAppear { text = hex ?? "" }
        .onChange(of: text) { _, _ in if !fieldFocused { return }; apply() }
    }

    private func apply() {
        var value = text.trimmingCharacters(in: .whitespaces).lowercased()
        if !value.isEmpty, !value.hasPrefix("#") { value = "#" + value }
        if WispColorWell.color(hex: value) != nil, value.count == 7 { hex = value }
    }
}
