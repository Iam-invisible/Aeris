import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// "Ask in the bar": the assistant's answer in a glass card under the command bar, where the suggestions would be.
///
/// Why: a quick question ("how many ounces in a cup") shouldn't open a side panel. The answer arrives where you
/// asked, the field stays focused for a follow-up (which continues the same chat), and "Open in Assistant" moves the
/// conversation to the panel when it grows. Long answers scroll inside the card so the bar never runs off the window.
struct CommandBarAnswerCard: View {
    let model: BrowserWindowModel
    let chat: AssistantChat
    let cardRadius: CGFloat
    @State private var answerHeight: CGFloat = 0

    private static let maxAnswerHeight: CGFloat = 320

    var body: some View {
        let ink = WispPalette.ink
        let question = chat.messages.last { $0.role == .user }?.text
        VStack(alignment: .leading, spacing: 12) {
            if let question {
                Text(question)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(ink.opacity(0.55))
                    .lineLimit(2)
            }
            reply
            HStack(spacing: 10) {
                Text("Type to ask a follow-up · Esc to close")
                    .font(.system(size: 11))
                    .foregroundStyle(ink.opacity(0.4))
                Spacer(minLength: 8)
                Button { model.continueBarAnswerInAssistant() } label: {
                    Label("Open in Assistant", systemImage: "sidebar.right")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(ink.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule(style: .continuous).fill(ink.opacity(0.07)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .wispSurface(cornerRadius: cardRadius)
        .wispShadow(radius: 28, y: 10, opacity: 0.16)
    }

    /// The last thing the assistant said since the question: the answer (streaming in), a note (it couldn't
    /// answer), or the thinking lines until the first words arrive.
    @ViewBuilder
    private var reply: some View {
        let lastQuestion = chat.messages.lastIndex { $0.role == .user }
        let since = lastQuestion.map { chat.messages[($0 + 1)...] } ?? chat.messages[...]
        if let message = since.last(where: { !$0.text.isEmpty }) {
            switch message.role {
            case .assistant:
                // As tall as the answer, scrolling only past the cap (a bare ScrollView would fill all the room it's offered).
                ScrollView {
                    AnswerView(text: message.text, isLive: chat.isResponding)
                        .padding(.trailing, 6)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { answerHeight = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(max(answerHeight, 18), Self.maxAnswerHeight))
            default:
                Text(message.text)
                    .font(.system(size: AnswerView.fontSize))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if chat.isResponding {
            WispThinking(chat.status ?? "Thinking")
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
        }
    }
}
