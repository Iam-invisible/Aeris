import SwiftUI

/// A small ⓘ that shows more about a setting in a floating card when the pointer rests on it, or when it's clicked
/// (then it stays until a click elsewhere or Escape).
///
/// Why: Settings used to explain every section in a paragraph under its card, which made the pages long and busy.
/// The explanation is still one hover away, and a click or the keyboard opens it too, so it isn't hover-only.
public struct WispInfoButton<Content: View>: View {
    let label: String
    let content: Content
    @State private var showing = false
    @State private var pinned = false
    @State private var hovering = false
    @State private var pending: Task<Void, Never>?

    public init(_ label: String = "More info", @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    public var body: some View {
        Button {
            pending?.cancel()
            pinned.toggle()
            showing = pinned
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(hovering || showing ? .secondary : .tertiary)
                .frame(width: 16, height: 16)
                .contentShape(Rectangle())
                .overlay(WispFocusRing(Circle()))
        }
        .buttonStyle(.plain)
        .onHover { inside in
            hovering = inside
            pending?.cancel()
            if inside {
                pending = Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(150))
                    guard !Task.isCancelled else { return }
                    showing = true
                }
            } else if !pinned {
                showing = false
            }
        }
        .onDisappear { pending?.cancel() }
        .wispPopover(isPresented: Binding(get: { showing }, set: { open in
            showing = open
            if !open { pinned = false }
        })) {
            content
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(0.8))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 280, alignment: .leading)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
        }
        .accessibilityLabel(label)
    }
}

public extension WispInfoButton where Content == Text {
    /// An ⓘ with a line or two of text.
    init(_ text: String, label: String = "More info") {
        self.init(label) { Text(text) }
    }
}

/// How a Wisp form shows its sections' footers.
public enum WispFormFooters: Sendable {
    /// A secondary paragraph under the section's card (sheets, setup).
    case text
    /// An ⓘ beside the section's header that shows the footer on hover (Settings).
    case info
}

public extension EnvironmentValues {
    /// How `.formStyle(.wisp)` draws section footers. Settings sets `.info`.
    @Entry var wispFormFooters: WispFormFooters = .text
}

/// A setting's name with an ⓘ after it, for a row whose explanation belongs to that one setting.
public struct WispInfoLabel: View {
    let title: String
    let info: String

    public init(_ title: String, info: String) {
        self.title = title
        self.info = info
    }

    public var body: some View {
        HStack(spacing: 4) {
            Text(title)
            WispInfoButton(info, label: "About \(title)")
        }
    }
}
