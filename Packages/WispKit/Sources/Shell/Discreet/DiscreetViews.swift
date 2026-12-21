import Assistant
import BrowserCore
import DesignSystem
import Notes
import SwiftUI

/// Notes in the discreet card: just the words. This site's note, or the scratchpad where there's no site.
struct DiscreetNotes: View {
    let model: BrowserWindowModel
    let notes: NotesStore
    let isShown: Bool
    @FocusState private var isFocused: Bool
    @State private var wantsScratchpad = false

    var body: some View {
        let site = wantsScratchpad ? nil : model.noteSite
        let text = Binding(get: { site.map(notes.note(for:)) ?? notes.scratchpad },
                           set: { new in if let site { notes.setNote(new, for: site) } else { notes.scratchpad = new } })
        VStack(alignment: .leading, spacing: 0) {
            TextEditor(text: text)
                .font(.system(size: 11.5))
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .focused($isFocused)
                .overlay(alignment: .topLeading) {
                    if text.wrappedValue.isEmpty {
                        Text("Note…").font(.system(size: 11.5)).foregroundStyle(.secondary)
                            .padding(.leading, 5).allowsHitTesting(false)
                    }
                }
                // Another note is another text: without this, undo would carry over to it.
                .id(site)
            if model.noteSite != nil {
                Button(site ?? "Scratchpad") { wantsScratchpad.toggle() }
                    .buttonStyle(.plain)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, 5)
                    .wispHelp(wantsScratchpad ? "Show this site's note" : "Show the scratchpad")
            }
        }
        .padding(.horizontal, 5)
        .padding(.bottom, 6)
        .onChange(of: isShown) { _, isShown in if !isShown, isFocused { model.leaveDiscreetCard() } }
    }
}

/// The chat in the discreet card: the same conversation as the side panel's, in small type with one plain line to ask in.
struct DiscreetChat: View {
    let model: BrowserWindowModel
    let chat: AssistantChat
    let isShown: Bool
    @State private var draft = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        if model.chatIsAvailable {
            VStack(alignment: .leading, spacing: 4) {
                messages
                if model.asksQuestions || model.actsOnRequests { field }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
            .onAppear { isFocused = true }
            .onChange(of: isShown) { _, isShown in if !isShown, isFocused { model.leaveDiscreetCard() } }
            .onChange(of: model.chatEngine) { _, _ in chat.followEngine() }
        } else {
            Text("The chat needs setting up. Open the side panel to see how.")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var messages: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(chat.messages) { message in
                    if !message.text.isEmpty || message.role == .plan {
                        MessageView(model: model, message: message, isLive: chat.isResponding && message.id == chat.messages.last?.id)
                    }
                }
                if chat.isResponding, chat.messages.last?.role == .user || chat.messages.last?.text.isEmpty == true {
                    Text(chat.status ?? "…").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.answerFontSize, 11.5)
        }
        .scrollIndicators(.never)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
    }

    private var field: some View {
        // Says who answers: the side panel's small print about where the words go doesn't fit here.
        TextField("Ask \(model.chatEngine.displayName)", text: $draft, axis: .vertical)
            .textFieldStyle(.plain)
            .font(.system(size: 11.5))
            .lineLimit(1...3)
            .focused($isFocused)
            .onSubmit {
                let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !question.isEmpty, !chat.isResponding else { return }
                draft = ""
                model.askInPanel(question)
            }
            .padding(.trailing, 14) // the resize corner
            .wispHelp(model.chatEngine.footnote)
    }
}
