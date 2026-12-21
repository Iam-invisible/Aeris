import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// The answer, formed from a piece of the orb: the droplet lands, spreads into a card, and the words breeze in.
/// Closing it runs the other way, back into the orb.
///
/// It's laid out at full size (and measured) while it's still hidden as the droplet, so it can grow straight to the
/// right height. Long answers scroll inside it. A plan shows its steps with Run, as in the side panel.
struct OrbAnswerCard: View {
    let model: BrowserWindowModel
    let place: OrbPlacement
    @State private var bodyHeight: CGFloat = 0
    @State private var headerHeight: CGFloat = 40

    /// The droplet's size as it lands (`OrbBody`).
    private static let seed: CGFloat = 20
    private static let radius: CGFloat = 18

    var body: some View {
        let isOpen = model.orb.state.hasAnswer
        let opensLeft = place.side < 0
        let scrolled = min(max(bodyHeight, 18), place.answerHeight - headerHeight)
        let shape = RoundedRectangle(cornerRadius: isOpen ? Self.radius : Self.seed / 2, style: .continuous)
        content(scrolled)
            .frame(width: place.width)
            .opacity(isOpen ? 1 : 0)
            .frame(width: isOpen ? place.width : Self.seed, height: isOpen ? scrolled + headerHeight : Self.seed,
                   alignment: opensLeft ? .topTrailing : .topLeading)
            .clipShape(shape)
            // Still jelly as it starts to spread, clear by the time it's a card.
            .background { shape.fill(OrbAnswerCard.jelly).opacity(isOpen ? 0 : 1) }
            .wispSurface(in: shape)
            .wispShadow(radius: 22, y: 8, opacity: isOpen ? 0.16 : 0)
            // While it's only a droplet the orb draws it: the card takes over in one frame, and on the way back it stays
            // until it's as small as the droplet again.
            .animation(isOpen || model.motion.animation == nil ? nil : .easeIn(duration: 0.08).delay(0.22)) {
                $0.opacity(isOpen ? 1 : 0)
            }
            .frame(width: place.width, alignment: opensLeft ? .trailing : .leading)
            .allowsHitTesting(isOpen)
            .accessibilityHidden(!isOpen)
            .onExitCommand { model.orb.dismissAnswer(model.motion) }
            .animation(model.motion.animation, value: bodyHeight)
    }

    private static let jelly = LinearGradient(colors: [.white, Color(red: 0.82, green: 0.86, blue: 0.93)],
                                              startPoint: .top, endPoint: .bottom)

    private func content(_ scrolled: CGFloat) -> some View {
        let chat = model.assistantChat
        let answer = AssistantOrb.answer(in: chat)
        return VStack(alignment: .leading, spacing: 0) {
            header(question: chat.messages.last { $0.role == .user }?.text)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerHeight = $0 }
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(answer) { message in
                        MessageView(model: model, message: message, isLive: model.orb.isFresh)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
                // A new view as it opens, so the words arrive with the card instead of having been there.
                .id(model.orb.state.hasAnswer)
                .transition(.identity)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bodyHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: scrolled)
        }
    }

    private func header(question: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(question ?? "")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 8)
            IconButton("sidebar.right", help: "Open in side panel", size: 22) { model.continueOrbInPanel() }
            IconButton("xmark", help: "Close", size: 22) { model.orb.dismissAnswer(model.motion) }
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }
}
