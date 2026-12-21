import BrowserCore
import DesignSystem
import SwiftUI

/// The question field: a capsule that grows out of the orb's side, with the orb sitting in its end like a send button.
/// Return asks, Escape (or clicking away while it's empty) closes it.
struct OrbField: View {
    static let height: CGFloat = 44

    let model: BrowserWindowModel
    let place: OrbPlacement

    var body: some View {
        let opensLeft = place.side < 0
        VStack(alignment: opensLeft ? .trailing : .leading, spacing: 10) {
            capsule(opensLeft)
                .transition(.modifier(active: OrbFieldShape(width: Self.height, opensLeft: opensLeft, contentOpacity: 0),
                                      identity: OrbFieldShape(width: place.width, opensLeft: opensLeft, contentOpacity: 1)))
            // With an answer out, the space below is the answer's.
            if !model.orb.state.hasAnswer {
                starters.transition(.opacity.combined(with: .offset(y: -8)))
            }
        }
        .frame(width: place.width, alignment: opensLeft ? .trailing : .leading)
    }

    private func capsule(_ opensLeft: Bool) -> some View {
        let orb = model.orb
        // AppKit's field, as in the command bar: SwiftUI's focus loses to the start page's search bar.
        return CommandTextField(
            text: orb.draft,
            placeholder: placeholder,
            accessibilityLabel: placeholder,
            fontSize: 14,
            onChange: { text, _ in
                orb.draft = text
                orb.nudge()
            },
            onMove: { _ in },
            onSubmit: { _ in model.sendFromOrb() },
            onCancel: { orb.closeField(model.motion) },
            onBlur: {
                // After the click that took the keyboard, which may be the orb's own.
                Task { @MainActor in if orb.state.isAsking, orb.draft.isEmpty { orb.closeField(model.motion) } }
            })
            .frame(height: 20)
            .padding(.leading, opensLeft ? 18 : 50)
            .padding(.trailing, opensLeft ? 50 : 18)
            .frame(width: place.width, height: Self.height)
            .modifier(OrbFieldShape(width: place.width, opensLeft: opensLeft, contentOpacity: 1))
    }

    private var placeholder: String {
        if model.orb.state.hasAnswer { return "Ask a follow-up" }
        guard model.asksQuestions else { return "Say what to do" }
        if model.hasReadablePage { return model.actsOnRequests ? "Ask about this page, or say what to do" : "Ask about this page" }
        return model.actsOnRequests ? "Ask, or say what to do" : "Ask anything"
    }

    /// What people reach for besides typing.
    private var starters: some View {
        VStack(alignment: place.side < 0 ? .trailing : .leading, spacing: 8) {
            HStack(spacing: 8) {
                if model.hasReadablePage, model.assistantMode(.pageSummaries) != .off {
                    OrbChip(title: "Summarize this page", systemImage: "text.badge.star") { model.summarizeSelectedPage() }
                }
                OrbChip(title: "Side panel", systemImage: "sidebar.right") { model.continueOrbInPanel() }
            }
            // Let people pick a provider directly, without cycling through another cloud service.
            if !model.isPrivate {
                ChatEnginePicker(model: model)
                    .wispSurface(in: RoundedRectangle(cornerRadius: 7))
                    .wispHelp(model.chatEngine.footnote)
            }
        }
    }
}

/// The capsule at any width between the orb's own and the whole field, so it can grow out of the orb and back in.
private struct OrbFieldShape: ViewModifier {
    let width: CGFloat
    let opensLeft: Bool
    let contentOpacity: Double

    func body(content: Content) -> some View {
        content
            .opacity(contentOpacity)
            .frame(width: width, height: OrbField.height, alignment: opensLeft ? .trailing : .leading)
            .clipShape(Capsule(style: .continuous))
            .wispSurface(in: Capsule(style: .continuous))
            .wispShadow(radius: 14, y: 4, opacity: 0.14)
    }
}

/// A small glass button under the field.
private struct OrbChip: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(WispPalette.ink.opacity(isHovering ? 1 : 0.75))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .wispSurface(in: Capsule(style: .continuous))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
    }
}
