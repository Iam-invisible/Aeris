import Assistant
import BrowserCore
import DesignSystem
import LiveText
import Study
import SwiftUI
import WebKit

/// Preview the exact text and the destination before sharing a selection with a chat provider.
struct SelectionQuestion: Identifiable {
    let id = UUID()
    let text: String
    let url: URL?
    let figure: Bool
    let space: UUID
    let provider: ChatEngine
}

struct SelectionQuestionSheet: View {
    let model: BrowserWindowModel
    let item: SelectionQuestion
    @State private var question = ""
    @Environment(\.wispDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(item.figure ? "Ask about this figure" : "Ask about this selection", systemImage: "sparkles").wispTitleFont(16)
            ScrollView {
                Text(item.text).frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }.frame(maxHeight: 132)
            if item.figure {
                Text("Only the labels, caption and recognized text above are used. Check the numbers first.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            TextField("Explain this step by step", text: $question, axis: .vertical).lineLimit(1...4)
            Text("Starts a new chat with \(item.provider.displayName) using this text and your question.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                Button("Ask \(item.provider.displayName)") {
                    dismiss()
                    model.askAbout(item, question: question)
                }.buttonStyle(.wispPrimary).keyboardShortcut(.defaultAction)
                    .disabled(model.assistantChat.isResponding || question.count > 500)
            }
        }.padding(20).frame(width: 450)
    }
}

extension BrowserWindowModel {
    func prepareQuestion(in web: WKWebView, figureAt point: CGPoint?) {
        guard !isProtected(web.url), asksQuestions, !isLockedOut, panicCover == nil else { return }
        let space = spaceID
        let url = web.url
        Task {
            var text = ""
            if let point {
                if let labels = await FigureReader.description(at: point, in: web) {
                    text = labels
                    if helpers.liveText, let recognized = await LiveTextOverlay.labels(at: point, in: web) {
                        text += "\n" + recognized
                    }
                }
            } else {
                text = await SelectionReader.read(web)?.text ?? ""
            }
            guard !isProtected(url), web.url == url, space == spaceID, asksQuestions, !isLockedOut, panicCover == nil else { return }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else {
                return showPageToolNote("Select text or right-click a labeled graph or equation first.")
            }
            selectionQuestion = SelectionQuestion(text: String(text.prefix(4000)), url: url, figure: point != nil,
                                                  space: space, provider: chatEngine)
        }
    }

    func askAbout(_ item: SelectionQuestion, question: String) {
        guard !isProtected(item.url), item.space == spaceID, item.provider == chatEngine, asksQuestions, !isLockedOut, panicCover == nil else { return }
        guard chatIsAvailable else { return openAssistant() }
        let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let ask: @MainActor (AssistantChat) -> Bool = { [weak self] chat in
            guard let self, !self.isProtected(item.url), self.chatEngine == item.provider, self.spaceID == item.space,
                  self.asksQuestions, !self.isLockedOut, self.panicCover == nil, !chat.isResponding else { return false }
            chat.reset(page: PageText(title: item.figure ? "Figure labels" : "Selected text", url: nil, text: item.text))
            chat.send(prompt.isEmpty ? "Explain this step by step." : prompt)
            return true
        }
        if orbAnswers { workInOrb { chat in ask(chat) } }
        else { openAssistant(); _ = ask(assistantChat) }
    }
}
