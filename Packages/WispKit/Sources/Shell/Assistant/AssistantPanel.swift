import AppKit
import Assistant
import BrowserCore
import DesignSystem
import SwiftUI

/// The side panel's assistant: summarize the page, ask about it, or ask anything. A new chat with a page open
/// is about that page; a question from the command bar isn't about any page.
struct AssistantPanelHost: View {
    let model: BrowserWindowModel

    var body: some View {
        if model.chatIsAvailable {
            AssistantPanel(model: model, chat: model.assistantChat)
        } else if let client = model.chatEngine.missingClient {
            MissingChatClientView(model: model, client: client)
        } else {
            VStack(spacing: 0) {
                AssistantUnavailableView(status: AssistantAvailability.status)
                // Cloud providers can still answer without Apple Intelligence.
                if !model.isPrivate { ChatEnginePicker(model: model).padding(.bottom, 16) }
            }
        }
    }
}

private struct AssistantPanel: View {
    let model: BrowserWindowModel
    let chat: AssistantChat
    @State private var draft = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            context
            if chat.messages.isEmpty {
                starters
                Spacer(minLength: 0)
            } else {
                messages
            }
            if asksQuestions || model.actsOnRequests {
                input
            }
            ChatEngineFooter(model: model)
        }
        .padding(12)
        .onChange(of: model.chatEngine) { _, _ in chat.followEngine() }
        .onAppear { inputFocused = true }
    }

    /// What the chat is about, and a way to start over.
    @ViewBuilder
    private var context: some View {
        if let page = chat.page {
            HStack(spacing: 6) {
                Image(systemName: "doc.text").foregroundStyle(.secondary)
                Text(page.title.isEmpty ? (page.url?.host() ?? "This page") : page.title)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                newChatButton
            }
            .font(.caption)
            if let current = model.selectedTab?.url, let url = page.url, current != url, !chat.isResponding {
                Button("Ask about this page instead") { Task { await model.startPageChat() } }
                    .buttonStyle(.wispText)
                    .font(.caption)
            }
        } else if !chat.messages.isEmpty {
            HStack {
                Text("Not about a page").font(.caption).foregroundStyle(.secondary)
                Spacer()
                newChatButton
            }
        }
    }

    private var newChatButton: some View {
        IconButton("square.and.pencil", help: "New chat", size: 22) {
            chat.reset(page: nil)
            draft = ""
        }
    }

    /// Responding, with no words of the answer yet.
    private var isWaiting: Bool {
        guard chat.isResponding, let last = chat.messages.last else { return false }
        return last.role == .user || (last.role == .assistant && last.text.isEmpty)
    }

    private var asksQuestions: Bool { model.assistantMode(.pageQuestions) != .off }
    private var summarizes: Bool { model.assistantMode(.pageSummaries) != .off }

    private var hasPage: Bool { ["http", "https"].contains(model.selectedTab?.url?.scheme?.lowercased()) }

    @ViewBuilder
    private var starters: some View {
        VStack(alignment: .leading, spacing: 10) {
            WispIconView(.spark, size: 22)
                .foregroundStyle(.tint)
                .padding(.top, 6)
            Text(starterText)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if hasPage, summarizes {
                AssistantStarter(title: "Summarize this page", systemImage: "text.badge.star") {
                    model.summarizeSelectedPage()
                }
            }
            // Study tools (Settings ▸ Tools), only while they're on.
            if hasPage, model.canExplain {
                AssistantStarter(title: "Explain the selected text simply", systemImage: "text.bubble") {
                    model.explainSelection()
                }
            }
            if hasPage, model.canQuiz {
                AssistantStarter(title: "Quiz me on this page", systemImage: "graduationcap") { model.quizMe() }
            }
        }
    }

    private var starterText: String {
        let text = switch (asksQuestions, hasPage && summarizes) {
        case (true, true): "Ask anything about this page, or get a quick summary."
        case (true, false): hasPage ? "Ask anything about this page." : "Ask anything."
        case (false, true): "Get a quick summary of this page."
        case (false, false): model.actsOnRequests ? "" : "Questions about pages are off in Settings ▸ Tools."
        }
        guard model.actsOnRequests else { return text }
        let example = model.assistantMode(.tabActions) != .off ? "“close my YouTube tabs”" : "“scroll to the reviews”"
        return (text.isEmpty ? "" : text + " ") + "Or say what to do, like \(example)."
    }

    private var placeholder: String {
        if model.actsOnRequests && !asksQuestions { return "Say what to do" }
        let aboutPage = chat.page != nil || (chat.messages.isEmpty && hasPage)
        if model.actsOnRequests { return aboutPage ? "Ask about this page, or say what to do" : "Ask, or say what to do" }
        return aboutPage ? "Ask about this page" : "Ask anything"
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(chat.messages) { message in
                        // The answer being written shows the thinking animation until its first words arrive.
                        if !(isWaiting && message.id == chat.messages.last?.id && message.role == .assistant) {
                            MessageView(model: model, message: message,
                                        isLive: chat.isResponding && message.id == chat.messages.last?.id)
                                .id(message.id)
                        }
                    }
                    if isWaiting {
                        WispThinking(chat.status ?? "Thinking")
                            .padding(.vertical, 4)
                            .transition(.opacity)
                            .id("thinking")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .onChange(of: chat.messages.last?.text) { _, _ in
                if let last = chat.messages.last { proxy.scrollTo(last.id, anchor: .bottom) }
            }
            .onChange(of: chat.messages.count) { _, _ in
                if isWaiting {
                    proxy.scrollTo("thinking", anchor: .bottom)
                } else if let last = chat.messages.last {
                    proxy.scrollTo(last.id, anchor: .bottom)
                }
            }
        }
    }

    /// One rounded field holding the question and its send (or stop) button, lit with the tint while typing.
    private var input: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return HStack(alignment: .bottom, spacing: 6) {
            TextField(placeholder, text: $draft, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .lineLimit(1...5)
                .focused($inputFocused)
                .onSubmit(submit)
                .padding(.vertical, 5)
            if chat.isResponding {
                AssistantSendButton(systemImage: "stop.fill", help: "Stop", isEnabled: true) { chat.stop() }
            } else {
                AssistantSendButton(systemImage: "arrow.up", help: "Send",
                                    isEnabled: !draft.trimmingCharacters(in: .whitespaces).isEmpty) { submit() }
            }
        }
        .padding(.leading, 11)
        .padding(.trailing, 5)
        .padding(.vertical, 4)
        .background(shape.fill(Color.primary.opacity(0.05)))
        .overlay(shape.strokeBorder(inputFocused ? AnyShapeStyle(.tint.opacity(0.55)) : AnyShapeStyle(Color.primary.opacity(0.08)),
                                    lineWidth: 1))
        .animation(model.motion.animation, value: inputFocused)
    }

    private func submit() {
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !chat.isResponding else { return }
        draft = ""
        model.askInPanel(question)
    }
}

/// One message in the chat, in the side panel and in the orb's answer.
struct MessageView: View {
    let model: BrowserWindowModel
    let message: AssistantChat.Message
    /// This answer is still being written.
    let isLive: Bool
    @State private var copied = false
    @Environment(\.answerFontSize) private var fontSize

    var body: some View {
        switch message.role {
        case .user:
            Text(message.text)
                .font(.system(size: fontSize))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.07)))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 28)
                .textSelection(.enabled)
        case .assistant:
            VStack(alignment: .leading, spacing: 4) {
                AnswerView(text: message.text, isLive: isLive)
                // A quiet way to take the answer elsewhere, once it's written.
                if !isLive {
                    IconButton(copied ? "checkmark" : "doc.on.doc", help: "Copy answer", size: 22) { copy() }
                        .opacity(0.7)
                        .padding(.leading, -4)
                        .transition(.opacity)
                }
            }
            .padding(.vertical, 2)
        case .plan:
            if let run = message.run {
                ActionPlanCard(model: model, messageID: message.id, run: run)
            }
        case .note:
            Label(message.text, systemImage: "exclamationmark.circle")
                .font(.callout)
                .foregroundStyle(.secondary)
        case .remembered:
            // Something kept in Memory about you, with a way to take it back right here.
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Image(systemName: AssistantTool.memory.icon)
                Text(message.factID == nil ? "Forgotten: \(message.text)" : "Remembered: \(message.text)")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                if message.factID != nil {
                    Button("Forget") { model.assistantChat.forgetRemembered(message.id) }
                        .buttonStyle(.wispText)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(message.text, forType: .string)
        copied = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

/// Why the assistant can't run, with a way to fix it when there is one.
struct AssistantUnavailableView: View {
    let status: AssistantStatus

    var body: some View {
        VStack(spacing: 10) {
            WispIconView(.spark, size: 28).foregroundStyle(.secondary)
            Text(status.message ?? "The assistant isn't available right now.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            if status == .appleIntelligenceOff {
                Button("Open Apple Intelligence Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.wispPill)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A suggestion to start from ("Summarize this page"): a soft card row, firmer under the pointer.
private struct AssistantStarter: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 18)
                Text(title).font(.system(size: 12.5, weight: .medium))
                Spacer(minLength: 0)
                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 34)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(hovering ? 0.08 : 0.045)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

/// Send (or stop) inside the question field: a small circle in the window's tint, faded until there's a question.
private struct AssistantSendButton: View {
    let systemImage: String
    let help: String
    let isEnabled: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(Circle().fill(isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary.opacity(0.18))))
                .brightness(hovering && isEnabled ? 0.06 : 0)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .onHover { hovering = $0 }
        .wispHelp(help)
        .accessibilityLabel(help)
    }
}
