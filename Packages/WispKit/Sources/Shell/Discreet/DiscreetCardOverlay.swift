import BrowserCore
import DesignSystem
import SwiftUI

/// The chat or notes as a small, see-through card over the page (`DiscreetCard`), in place of the side panel.
///
/// It's only there under the pointer: move off it and nothing of it is left to see, point at its spot and it's back.
/// Drag the top to move it, the corner to resize it, and the slider to make it fainter. The sheet is a plain fill, not
/// `wispSurface`: glass and blur stand out more the clearer they get, and this is meant not to.
struct DiscreetCardOverlay: View {
    let model: BrowserWindowModel
    /// The card while it's dragged or its slider moves; saved once at the end.
    @State private var draft: DiscreetCard?
    @State private var isHovering = false
    /// Just opened and not pointed at yet: it shows until the pointer has been on it, or opening it from the keyboard
    /// would seem to do nothing.
    @State private var isNew = true
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    private static let space = "discreet card"

    var body: some View {
        GeometryReader { proxy in
            if let panel = model.discreetPanel {
                let saved = model.settings.settings.discreetCard
                let card = draft ?? saved
                let frame = card.frame(in: proxy.size)
                content(panel, card, saved, page: proxy.size)
                    .frame(width: frame.width, height: frame.height)
                    .offset(x: frame.minX, y: frame.minY)
                    .transition(.opacity)
            }
        }
        .coordinateSpace(.named(Self.space))
        .onChange(of: model.discreetPanel) { _, panel in
            if panel == nil { isHovering = false }
            isNew = !isHovering
        }
    }

    /// VoiceOver has no pointer to bring it back with, so there it stays.
    private var isShown: Bool { isHovering || isNew || draft != nil || voiceOver }

    private func content(_ panel: SidePanel, _ card: DiscreetCard, _ saved: DiscreetCard, page: CGSize) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        let paper = Color(nsColor: .windowBackgroundColor)
        return VStack(spacing: 0) {
            controls(panel, card)
                .frame(height: 24)
                .contentShape(Rectangle())
                .gesture(drag { saved.moved(by: $0, in: page) })
            Group {
                if panel == .notes, let tools = model.powerTools {
                    DiscreetNotes(model: model, notes: tools.notes, isShown: isShown)
                } else if panel == .assistant {
                    DiscreetChat(model: model, chat: model.assistantChat, isShown: isShown)
                }
            }
            // A thin halo in the sheet's own color: white words on a white page could vanish otherwise.
            .shadow(color: paper, radius: 1)
            .shadow(color: paper.opacity(0.8), radius: 1)
            .opacity(card.contentOpacity)
        }
        .background {
            shape.fill(paper).opacity(card.backgroundOpacity)
            shape.strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
        }
        .overlay(alignment: .bottomTrailing) { grip(saved, page: page).opacity(0.6) }
        .clipShape(shape)
        .opacity(isShown ? 1 : 0)
        .animation(model.motion.animation, value: isShown)
        // Outside the fade, so its spot still feels the pointer while there's nothing to see.
        .contentShape(shape)
        .onHover { hovering in
            isHovering = hovering
            if hovering { isNew = false }
        }
        .onExitCommand { model.closeSidePanel() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(panel == .notes ? "Discreet notes" : "Discreet chat")
    }

    private func controls(_ panel: SidePanel, _ card: DiscreetCard) -> some View {
        HStack(spacing: 2) {
            if let other = model.otherDiscreetPanel {
                IconButton(other.feature.systemImage, help: "Switch to \(other.title.lowercased())", size: 20) {
                    withMotion(model.motion) { model.sidePanel = other }
                }
            }
            WispSlider("Transparency", value: Binding(
                get: { 1 - (card.backgroundOpacity - DiscreetCard.opacityRange.lowerBound) / Self.opacitySpan },
                set: { level in
                    var changed = draft ?? model.settings.settings.discreetCard
                    changed.opacity = DiscreetCard.opacityRange.lowerBound + (1 - level) * Self.opacitySpan
                    draft = changed
                    // The arrow keys and VoiceOver change it without a drag, so there's no end to save at.
                    if !isSliding { save() }
                }), onEditingChanged: { editing in
                    isSliding = editing
                    if !editing { save() }
                })
                .frame(maxWidth: 80)
                .padding(.horizontal, 4)
                .wispHelp("Transparency")
            Spacer(minLength: 0)
            IconButton("sidebar.right", help: "Back to the side panel", size: 20) { model.setDiscreet(false) }
            IconButton("xmark", help: "Close", size: 20) { model.closeSidePanel() }
        }
        .padding(.horizontal, 5)
    }

    @State private var isSliding = false
    private static let opacitySpan = DiscreetCard.opacityRange.upperBound - DiscreetCard.opacityRange.lowerBound

    private func grip(_ saved: DiscreetCard, page: CGSize) -> some View {
        Image(systemName: "arrow.down.right")
            .font(.system(size: 8, weight: .bold))
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
            .gesture(drag { saved.resized(by: $0, in: page) })
            .pointerStyle(.frameResize(position: .bottomTrailing))
            .accessibilityHidden(true)
    }

    /// Measured in the page, not in the card, which moves under the pointer.
    private func drag(_ change: @escaping (CGSize) -> DiscreetCard) -> some Gesture {
        DragGesture(minimumDistance: 2, coordinateSpace: .named(Self.space))
            .onChanged { draft = change($0.translation) }
            .onEnded { _ in save() }
    }

    private func save() {
        guard let draft else { return }
        model.settings.update { $0.discreetCard = draft }
        self.draft = nil
    }
}
