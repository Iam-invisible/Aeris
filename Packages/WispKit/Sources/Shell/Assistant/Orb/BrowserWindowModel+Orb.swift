import Assistant
import BrowserCore
import DesignSystem
import Foundation

/// The assistant's orb in a window. While it's on, it's where the assistant answers: questions from the orb or the
/// command bar, page summaries and requests to do something. The side panel is one click away for longer chats.
extension BrowserWindowModel {
    /// The orb is on this page: not over Wisp's own pages (their buttons are in that corner), not in focus mode, and
    /// not while the assistant is in the side panel.
    var showsOrb: Bool {
        guard #available(macOS 26, *) else { return false }
        return settings.settings.showsAssistantOrb && !isFocusing && appPage == nil && sidePanel != .assistant
    }

    /// The orb takes what's asked now, instead of the side panel.
    var orbAnswers: Bool { showsOrb && chatIsAvailable }

    var asksQuestions: Bool { assistantMode(.pageQuestions) != .off }

    /// A web page the assistant could read is in front.
    var hasReadablePage: Bool { ["http", "https"].contains(selectedTab?.url?.scheme?.lowercased()) }

    /// Show Assistant: the orb's field while the orb is on, else the side panel.
    func toggleAssistant() {
        guard isEnabled(.assistant) else { return }
        // Once the chat is the discreet card, that's where it opens.
        if settings.settings.discreetCard.isOn { return toggleSidePanel(.assistant) }
        // Without questions or requests there'd be nothing to type; the side panel says what's off or missing.
        guard orbAnswers, asksQuestions || actsOnRequests else { return toggleSidePanel(.assistant) }
        if orb.state.isAsking { orb.closeField(motion) } else { orb.openField(motion) }
    }

    /// Runs something in the chat with the orb thinking until it's done.
    func workInOrb(_ ask: @escaping @MainActor (AssistantChat) async -> Bool) {
        let chat = assistantChat
        orb.work(on: chat, motion: motion, showsAnswer: { [weak self] in self?.sidePanel != .assistant }) { await ask(chat) }
    }

    /// Return in the orb's field. Something to do is planned; a question carries on the chat while its answer is out
    /// or it's still about this page, and otherwise starts a new one about the page in front.
    func sendFromOrb() {
        let question = orb.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !assistantChat.isResponding else { return }
        // Once the orb is at work, not before (see `AssistantOrb`).
        defer { orb.draft = "" }
        if shouldAct(on: question) || !asksQuestions { return act(question) }
        let provider = chatEngine
        let url = selectedTab?.url
        let carriesOn = orb.state.hasAnswer || (url != nil && assistantChat.page?.url == url)
        workInOrb { [weak self] chat in
            if !carriesOn {
                let page = await self?.readSelectedPage()
                guard !Task.isCancelled, self?.chatEngine == provider else { return false }
                chat.reset(page: page)
            }
            chat.send(question)
            return true
        }
    }

    /// The orb's chat moves to the side panel, to keep going there.
    func continueOrbInPanel() {
        orb.reset()
        openAssistant()
    }
}
