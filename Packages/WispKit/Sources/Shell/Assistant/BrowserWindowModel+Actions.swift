import Assistant
import BrowserCore
import DesignSystem
import Foundation
import WebEngine
import WebKit

/// The assistant doing things in the browser: a request becomes a plan card in the chat (`ActionPlanner`),
/// and the steps run here once approved. In automatic mode the safe and undoable steps run right away; a step
/// that submits, buys, sends or deletes always waits for its own confirm. Nothing here exists until asked.
extension BrowserWindowModel {
    /// Whether the assistant may plan any actions (Tab and Space actions or Actions on pages isn't off). Plans are
    /// made by the model on the Mac even when a cloud provider answers questions.
    var actsOnRequests: Bool {
        (assistantMode(.tabActions) != .off || assistantMode(.pageActions) != .off)
            && (chatEngine == .appleIntelligence || assistantIsAvailable)
    }

    /// Text that asks for something to be done rather than answered.
    func shouldAct(on text: String) -> Bool {
        if assistantMode(.compareTabs) != .off, ResearchBrief.isRequest(text) { return true }
        guard actsOnRequests else { return false }
        if ActionDetection.isAction(text) { return true }
        // "Try again" after a request to do something does it again.
        return ActionDetection.isRetry(text) && (assistantState as? AssistantChat)?.lastActionRequest != nil
    }

    /// Plans the request in the orb, or in the assistant panel without it. Run (or automatic mode) does it.
    func act(_ request: String) {
        if assistantMode(.compareTabs) != .off, ResearchBrief.isRequest(request) {
            if orb.state.isAsking { orb.closeField(motion) }
            return researchTabs(request)
        }
        guard actsOnRequests else { return }
        if orbAnswers {
            return workInOrb { [weak self] _ in
                self?.plan(request)
                return self != nil
            }
        }
        openAssistant()
        guard assistantIsAvailable else { return }
        plan(request)
    }

    private func plan(_ request: String) {
        assistantChat.act(request, context: { [weak self] in
            await self?.actionContext() ?? ActionContext(tabs: [], spaces: [], currentSpaceID: nil, allowsTabActions: false)
        }, answerOtherwise: assistantMode(.pageQuestions) != .off) { [weak self] id in
            self?.planReady(id)
        }
    }

    /// What the planner sees now: this Space's tabs, the Spaces, and the page's controls if page actions are on.
    func actionContext() async -> ActionContext {
        let selected = store.selectedID
        let tabs = store.tabs.filter { !isProtected($0.url) }.map {
            ActionContext.Tab(id: $0.id, title: $0.displayTitle, url: $0.url, isPinned: $0.isPinned, isMuted: $0.isMuted,
                              isSelected: $0.id == selected, isPicked: store.multiSelection.contains($0.id),
                              lastActivated: $0.lastActivated)
        }
        var controls: [PageControl]?
        if assistantMode(.pageActions) != .off, let tab = selectedTab,
           ["http", "https"].contains(tab.url?.scheme?.lowercased()), let webView = liveWebView(for: tab.id) {
            controls = await PageActionsScript.controls(in: webView) ?? []
            if isProtected(webView.url) || isProtected(tab.url) { controls = nil }
        }
        return ActionContext(tabs: tabs.filter { !isProtected($0.url) }, spaces: spaces.map { ActionContext.SpaceInfo(id: $0.id, name: $0.name) },
                             currentSpaceID: isPrivate ? nil : spaceID,
                             allowsTabActions: assistantMode(.tabActions) != .off, pageControls: controls,
                             allowsPageActions: assistantMode(.pageActions) != .off)
    }

    /// A new plan: start it at once when every step's feature is set to run automatically.
    private func planReady(_ id: UUID) {
        guard let run = assistantChat.run(for: id), !run.plan.automaticPrefix.isEmpty else { return }
        let automatic = run.plan.steps.allSatisfy {
            assistantMode($0.action.isPageAction ? .pageActions : .tabActions) == .automatic
        }
        if automatic { runPlan(id) }
    }

    // MARK: The plan card's buttons

    func runPlan(_ id: UUID) {
        // A new-tab search left open on the start page would float over the pages the plan opens.
        dismissCommandBar()
        assistantChat.updateRun(id) { $0.start() }
        continuePlan(id)
    }

    func confirmPlanStep(_ id: UUID) {
        assistantChat.updateRun(id) { $0.confirm() }
        continuePlan(id)
    }

    func stopPlan(_ id: UUID) {
        assistantChat.updateRun(id) { $0.cancel() }
    }

    func undoPlan(_ id: UUID) {
        var records: [ActionUndo] = []
        assistantChat.updateRun(id) { records = $0.takeUndo() }
        for record in records { apply(record) }
        if !records.isEmpty { sessionChanged() }
    }

    // MARK: Running

    private func continuePlan(_ id: UUID) {
        let chat = assistantChat
        Task { @MainActor [weak self] in
            while let self {
                var next: ActionStep?
                chat.updateRun(id) { next = $0.next() }
                guard let step = next else { return }
                let pageTab = chat.run(for: id)?.plan.pageTabID
                let (outcome, undo) = await self.perform(step, pageTab: pageTab)
                chat.updateRun(id) { $0.record(step, outcome, undo: undo) }
                // Give the page a moment to react before the next page step (a field filling in, a menu opening).
                if step.action.isPageAction { try? await Task.sleep(for: .milliseconds(300)) }
            }
        }
    }

    private func perform(_ step: ActionStep, pageTab: UUID?) async -> (ActionOutcome, [ActionUndo]) {
        switch step.action {
        case .select(let id):
            guard tabExists(id) else { return (.failed(gone), []) }
            select(id)
        case .close(let ids):
            var undo: [ActionUndo] = []
            for id in ids {
                guard let tab = allTabs.first(where: { $0.id == id }), let space = spaceID(containing: id) else { continue }
                if let url = tab.url {
                    let index = ensureStore(space).tabs.firstIndex { $0.id == id } ?? 0
                    undo.append(.reopen(url: url, title: tab.displayTitle, spaceID: space, pinned: tab.isPinned, index: index))
                }
                close(id)
            }
            return (.done, undo)
        case .pin(let ids, let pinned):
            let changed = ids.filter { id in allTabs.first { $0.id == id }.map { $0.isPinned != pinned } ?? false }
            for id in changed { setPinned(id, pinned) }
            sessionChanged()
            return (.done, changed.isEmpty ? [] : [.setPinned(changed, !pinned)])
        case .mute(let ids, let muted):
            guard isEnabled(.media) else { return (.failed("Sound controls are off in Settings ▸ Tools."), []) }
            let changed = allTabs.filter { ids.contains($0.id) && $0.isMuted != muted }
            for tab in changed { toggleMute(tab) }
            return (.done, changed.isEmpty ? [] : [.setMuted(changed.map(\.id), !muted)])
        case .move(let ids, let target):
            guard spaces.contains(where: { $0.id == target }) else { return (.failed("That Space is gone."), []) }
            var undo: [ActionUndo] = []
            for id in ids {
                guard let from = spaceID(containing: id), from != target else { continue }
                let index = ensureStore(from).tabs.firstIndex { $0.id == id } ?? 0
                moveTab(id, toSpace: target)
                undo.append(.moveBack(tabID: id, spaceID: from, index: index))
            }
            return (.done, undo)
        case .split(let left, let right):
            guard tabExists(left), tabExists(right) else { return (.failed(gone), []) }
            select(left)
            openInSplit(right)
        case .switchSpace(let id):
            guard spaces.contains(where: { $0.id == id }) else { return (.failed("That Space is gone."), []) }
            switchSpace(to: id)
        case .open(let url, let newTab):
            load(url, newTab: newTab)
        case .search(let query, let newTab):
            load(settings.settings.searchEngine.searchURL(for: query), newTab: newTab)
        case .goBack:
            goBack()
        case .goForward:
            goForward()
        case .reload:
            reload()
        case .reader:
            guard isEnabled(.reader) else { return (.failed("Reader is off in Settings ▸ Tools."), []) }
            if !isReaderOpen { toggleReader() }
        case .scrollTo(let planned), .click(let planned), .fill(let planned, _, _):
            var control = planned
            let webView: WKWebView
            if planned.isOnLaterPage {
                // A page an earlier step opened: wait for it, find what the step names, and check it again.
                guard let found = await findOnLoadingPage(planned, for: step.action) else {
                    return (.failed("Couldn't find “\(planned.label.prefix(40))” on the page that opened. You can ask again on that page."), [])
                }
                if let problem = Self.needsAnotherLook(found.control, for: step) { return (.failed(problem), []) }
                (webView, control) = found
            } else {
                guard let pageTab, let live = liveWebView(for: pageTab) else {
                    return (.failed("The page isn't open any more."), [])
                }
                webView = live
            }
            let outcome: PageActionsScript.Outcome
            switch step.action {
            case .scrollTo: outcome = await PageActionsScript.scroll(to: control, in: webView)
            case .click: outcome = await PageActionsScript.click(control, in: webView)
            case .fill(_, let text, let submit): outcome = await PageActionsScript.fill(control, text: text, submit: submit, in: webView)
            default: outcome = .gone
            }
            return (Self.outcome(outcome, control: control), [])
        }
        return (.done, [])
    }

    private var gone: String { "That tab isn't open any more." }

    /// Waits (up to about 15 seconds) for the selected tab's page to load and show the control a step names.
    private func findOnLoadingPage(_ wanted: PageControl, for action: BrowserAction) async -> (webView: WKWebView, control: PageControl)? {
        let purpose: PageControlMatcher.Purpose = switch action {
        case .click: .click
        case .fill: .fill
        default: .scroll
        }
        for attempt in 0..<30 {
            if Task.isCancelled { return nil }
            if attempt > 0 { try? await Task.sleep(for: .milliseconds(500)) }
            guard let tab = selectedTab, let webView = liveWebView(for: tab.id), !webView.isLoading,
                  let controls = await PageActionsScript.controls(in: webView),
                  let match = PageControlMatcher.best(for: wanted.label, after: wanted.searchedFor, purpose: purpose, in: controls) else { continue }
            return (webView, match)
        }
        return nil
    }

    /// A control found on a page that opened during the plan was only judged by the step's words. If it turns out
    /// to need a confirm (or be a private field), it isn't used: the user asks again on that page.
    private static func needsAnotherLook(_ control: PageControl, for step: ActionStep) -> String? {
        let label = "“\(control.label.prefix(40))”"
        switch step.action {
        case .click where control.clickNeedsConfirmation && step.risk != .confirm,
             .fill(_, _, true) where control.submitNeedsConfirmation && step.risk != .confirm:
            return "On that page it's \(label), which can't be undone, so it wasn't pressed. Ask again there to do it."
        case .fill where control.isPrivateField:
            return "The assistant doesn't type into password or card fields."
        default:
            return nil
        }
    }

    private func tabExists(_ id: UUID) -> Bool { allTabs.contains { $0.id == id } }

    private func setPinned(_ id: UUID, _ pinned: Bool) {
        guard let space = spaceID(containing: id) else { return }
        let owner = ensureStore(space)
        withMotion(motion) { owner.setPinned(id, pinned) }
    }

    private func load(_ url: URL, newTab: Bool) {
        if !newTab, let tab = selectedTab {
            controller(for: tab).load(url)
            sessionChanged()
        } else {
            openNewTab(url: url)
        }
    }

    private static func outcome(_ outcome: PageActionsScript.Outcome, control: PageControl) -> ActionOutcome {
        let label = control.label.isEmpty ? "that field" : "“\(control.label.prefix(40))”"
        switch outcome {
        case .done: return .done
        case .gone: return .failed("The page changed, so \(label) couldn't be found. Ask again to try once more.")
        case .disabled: return .failed("\(label.prefix(1).uppercased() + label.dropFirst()) can't be used right now.")
        case .refused: return .failed("The assistant doesn't type into password or card fields.")
        }
    }

    private func apply(_ record: ActionUndo) {
        switch record {
        case .reopen(let url, let title, let space, let pinned, let index):
            // Undo runs newest first, so each tab goes back into the list as it was before it closed.
            let target = spaces.contains(where: { $0.id == space }) || isPrivate ? ensureStore(space) : store
            let tab = BrowserTab(url: url, title: title, isPinned: pinned)
            tab.favicon = FaviconLoader.shared.cached(host: url.host())
            withMotion(motion) { target.insert(tab, at: min(index, target.tabs.count), select: false) }
            controller(for: tab).ensureWebView()
        case .moveBack(let tabID, let space, let index):
            guard spaces.contains(where: { $0.id == space }), spaceID(containing: tabID) != nil else { return }
            // `moveTab` adds it as a new tab and selects it; put it back where it was and keep what was in front.
            let owner = ensureStore(space)
            let selected = owner.selectedID
            moveTab(tabID, toSpace: space)
            withMotion(motion) {
                if let tab = owner.close(tabID, remember: false) {
                    owner.insert(tab, at: min(index, owner.tabs.count), select: false)
                }
                if let selected, owner.tab(selected) != nil { owner.select(selected) }
            }
        case .setPinned(let ids, let pinned):
            for id in ids { setPinned(id, pinned) }
        case .setMuted(let ids, let muted):
            for tab in allTabs where ids.contains(tab.id) && tab.isMuted != muted { toggleMute(tab) }
        }
    }
}
