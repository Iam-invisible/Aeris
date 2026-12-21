import Assistant
import BrowserCore
import DesignSystem
import Foundation

/// The assistant in a window: the side panel's chat, Summarize Page, and questions from the command bar.
/// Nothing is made until the assistant is first used, and the chat is gone when the window closes (only
/// Memory about you, when it's on, lasts between chats).
extension BrowserWindowModel {
    /// This window's chat, made the first time it's needed.
    var assistantChat: AssistantChat {
        if let chat = assistantState as? AssistantChat { return chat }
        let chat = AssistantChat(page: nil)
        // Private windows neither use nor add to Memory about you.
        chat.memoryMode = { [weak self] in
            guard let self, !self.isPrivate else { return .off }
            return self.assistantMode(.memory)
        }
        chat.engine = { [weak self] in self?.chatEngine ?? .appleIntelligence }
        assistantState = chat
        return chat
    }

    /// How one assistant feature behaves now (off while the Assistant switch is off).
    func assistantMode(_ tool: AssistantTool) -> AssistantMode {
        if [.pageQuestions, .pageSummaries, .pageActions, .quizzes, .explainSimply].contains(tool),
           let tab = selectedTab, isProtected(tab.url) || isProtected(liveWebView(for: tab.id)?.url) { return .off }
        return settings.settings.assistantMode(tool)
    }

    func protectionChanged() {
        discardProtectedPreviews()
        if let chat = assistantState as? AssistantChat, isProtected(chat.page?.url) { chat.reset(page: nil) }
        if isProtected(selectionQuestion?.url) { selectionQuestion = nil }
        for tab in allTabs where isProtected(tab.url) { endReaderSummary(for: tab.id) }
    }

    /// Who answers this window's chat. Private windows keep to the model on the Mac, whatever is picked.
    var chatEngine: ChatEngine { isPrivate ? .appleIntelligence : settings.settings.chatEngine }

    /// Check for a missing CLI only when a cloud provider is selected. Sign-in is checked on demand.
    var chatIsAvailable: Bool {
        chatEngine == .appleIntelligence ? assistantIsAvailable : chatEngine.missingClient == nil
    }

    /// Whether the model on the Mac can answer now. Only asked while the assistant is switched on.
    var assistantIsAvailable: Bool { AssistantAvailability.status.isAvailable }

    func openAssistant() {
        guard isEnabled(.assistant), sidePanel != .assistant else { return }
        stopZapping()
        withMotion(motion) { sidePanel = .assistant }
    }

    /// Reads the selected page, or nil if it has no text (or isn't loaded).
    func readSelectedPage() async -> PageText? {
        guard let tab = selectedTab, ["http", "https"].contains(tab.url?.scheme?.lowercased()),
              !isProtected(tab.url), let webView = liveWebView(for: tab.id), !isProtected(webView.url),
              let page = await PageReader.read(webView), !isProtected(page.url), !isProtected(webView.url),
              selectedTab?.id == tab.id else { return nil }
        return page
    }

    /// A question typed in the chat itself (side panel or discreet card). A new chat with a page open is about that page.
    func askInPanel(_ question: String) {
        let chat = assistantChat
        if shouldAct(on: question) || (!asksQuestions && actsOnRequests) {
            act(question)
        } else if chat.messages.isEmpty, chat.page == nil, hasReadablePage {
            let provider = chatEngine
            Task {
                let page = await readSelectedPage()
                guard chatEngine == provider else { return }
                chat.reset(page: page)
                chat.send(question)
            }
        } else {
            chat.send(question)
        }
    }

    func startPageChat() async {
        assistantChat.reset(page: await readSelectedPage())
    }

    func summarizeSelectedPage() {
        guard assistantMode(.pageSummaries) != .off else { return }
        let provider = chatEngine
        if orbAnswers {
            return workInOrb { [weak self] chat in
                guard let page = await self?.readSelectedPage() else {
                    self?.showPageToolNote("There's no text on this page to summarize.")
                    return false
                }
                guard !Task.isCancelled, self?.chatEngine == provider else { return false }
                chat.reset(page: page)
                chat.summarize()
                return true
            }
        }
        openAssistant()
        guard chatIsAvailable else { return }
        Task {
            guard let page = await readSelectedPage() else {
                showPageToolNote("There's no text on this page to summarize.")
                return
            }
            guard chatEngine == provider else { return }
            assistantChat.reset(page: page)
            assistantChat.summarize()
        }
    }

    /// A question typed in the command bar: a new chat that isn't about any page.
    func askAssistant(_ question: String) {
        guard assistantMode(.commandBarQuestions) != .off || asksInBar else { return }
        if shouldAct(on: question) { return act(question) } // "?close my YouTube tabs"
        if orbAnswers {
            return workInOrb { chat in
                chat.reset(page: nil)
                chat.send(question)
                return true
            }
        }
        openAssistant()
        assistantChat.reset(page: nil)
        assistantChat.send(question)
    }

    /// "Ask in the bar" is on (with the Assistant) and the model can answer now.
    var asksInBar: Bool {
        isEnabled(.assistant) && isEnabled(.askBar) && chatIsAvailable
    }

    /// Answers in the command bar: the answer shows under the field and the bar stays open for a follow-up, which
    /// continues the same chat. The first question starts a new chat, as asking with ? does.
    func askInBar(_ question: String) {
        if !commandBar.isAnswering {
            assistantChat.reset(page: nil)
        } else if assistantChat.isResponding {
            assistantChat.stop() // A follow-up typed before the answer finished replaces it.
        }
        assistantChat.send(question)
        commandBar.text = ""
        commandBar.completion = nil
        commandBar.selectedIndex = 0
        withMotion(motion) { commandBar.isAnswering = true }
    }

    /// The answer in the bar moves to the assistant panel, to keep chatting there.
    func continueBarAnswerInAssistant() {
        dismissCommandBar()
        openAssistant()
    }
}
