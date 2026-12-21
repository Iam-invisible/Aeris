import AppKit
import BrowserCore
import DesignSystem
import PageMemory
import Study
import WebKit

/// What was found on a tab's page: ideas you've met and the page's main ones you haven't.
struct IdeaPage: Equatable {
    let url: URL
    var ideas: PageIdeas
    /// Whether the chip with the count is up.
    var isOffered = false
    /// The new idea being shown, once you started stepping through them.
    var step: Int?
}

/// The card by an underlined idea.
struct IdeaCardState: Identifiable {
    let id = UUID()
    let idea: KnownIdea
    /// The idea's words, in the window's content (top-left origin).
    let anchor: CGRect
    var isPointerInside = false
}

extension ConveniencesWindowState {
    func forgetIdeas(_ tabID: UUID) {
        ideaTasks.removeValue(forKey: tabID)?.cancel()
        if ideaPages[tabID] != nil { ideaPages[tabID] = nil }
        if ideaCard != nil { ideaCard = nil }
    }
}

/// "Ideas you know" in one window: pages in front are looked through for ideas you've met, those get a dotted underline
/// with a card, and a chip says how many of the page's main ideas are new. Never in private windows or on the sites
/// `PageTextPolicy` leaves alone (banks, mail, health).
extension BrowserWindowModel {
    /// Looks through a page that just loaded or came into view.
    /// - Parameter asked: from the tool finder: says what it found even when it isn't much.
    func findIdeas(in tab: BrowserTab, again: Bool = false, asked: Bool = false) {
        guard helpers.knownIdeas, !isPrivate, let url = tab.url,
              PageTextPolicy.mayIndex(url, isPrivate: isPrivate, shieldsOffSites: settings.settings.shieldsOffSites) else {
            if asked { showPageToolNote("\(Brand.name) doesn't look for ideas on this page.") }
            return
        }
        if !again, !asked, conveniencesIfMade?.ideaPages[tab.id]?.url == url { return }
        let state = conveniences
        state.ideaTasks[tab.id]?.cancel()
        state.ideaTasks[tab.id] = Task { [weak self, weak tab] in
            // The page gets to settle first; nothing here is urgent.
            if !again, !asked { try? await Task.sleep(for: .milliseconds(600)) }
            guard let self else { return }
            let library = await KnownIdeas.shared.library(for: self)
            guard !library.isEmpty || asked else { return }
            var found: PageIdeas?
            for attempt in 0..<2 {
                // Pages that write their text late get a second look.
                if attempt > 0 { try? await Task.sleep(for: .seconds(2.5)) }
                guard !Task.isCancelled, let tab, tab.url == url, self.isVisible(tab.id),
                      let webView = self.liveWebView(for: tab.id) else { return }
                found = await IdeaScripts.scan(webView, for: Array(library.ideas.keys))
                if found != nil || asked { break }
            }
            guard !Task.isCancelled, let tab, tab.url == url else { return }
            guard let found else {
                if asked { self.showPageToolNote("There isn't enough text here to look through.") }
                return
            }
            self.show(found, on: tab, url: url, asked: asked)
        }
    }

    private func show(_ ideas: PageIdeas, on tab: BrowserTab, url: URL, asked: Bool) {
        let state = conveniences
        var page = IdeaPage(url: url, ideas: ideas)
        if let old = state.ideaPages[tab.id], old.url == url, old.isOffered, old.step == nil { page.isOffered = true }
        if asked {
            guard !ideas.fresh.isEmpty else {
                state.ideaPages[tab.id] = page
                showPageToolNote(ideas.summary)
                return
            }
            page.isOffered = true
        } else if ideas.isWorthOffering, let key = PageKey.key(for: url), state.offeredIdeaPages.insert(key).inserted {
            page.isOffered = true
            hideIdeaOfferLater(tab.id, url: url)
        }
        withMotion(motion) { state.ideaPages[tab.id] = page }
        if asked { showNextIdea(tab.id) }
    }

    /// The count leaves by itself, unless you started stepping through the new ideas.
    private func hideIdeaOfferLater(_ tabID: UUID, url: URL) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, let page = self.conveniencesIfMade?.ideaPages[tabID], page.url == url, page.step == nil else { return }
            self.dismissIdeaOffer(tabID)
        }
    }

    func dismissIdeaOffer(_ tabID: UUID) {
        withMotion(motion) {
            conveniencesIfMade?.ideaPages[tabID]?.isOffered = false
            conveniencesIfMade?.ideaPages[tabID]?.step = nil
        }
    }

    /// "What's new to me here" in the tool finder.
    func showNewIdeas() {
        guard let tab = selectedTab else { return }
        findIdeas(in: tab, asked: true)
    }

    /// Goes to the page's next new idea, back to the first after the last.
    func showNextIdea(_ tabID: UUID) {
        guard let page = conveniencesIfMade?.ideaPages[tabID], !page.ideas.fresh.isEmpty,
              let webView = liveWebView(for: tabID) else { return }
        let next = page.step.map { ($0 + 1) % page.ideas.fresh.count } ?? 0
        withMotion(motion) { conveniences.ideaPages[tabID]?.step = next }
        let key = page.ideas.fresh[next].key
        Task { await IdeaScripts.show(key, in: webView) }
    }

    /// You saved a card, highlighted something or had something explained: the page in front shows it right away.
    func ideasChanged() {
        guard let tab = selectedTab, !tab.isLoading else { return }
        findIdeas(in: tab, again: true)
    }

    /// Keeps the terms an explanation defined, with where you were reading.
    func rememberExplained(_ terms: [ExplainedTerm], pageTitle: String?) {
        guard helpers.knownIdeas, !isPrivate, !terms.isEmpty, let url = selectedTab?.url,
              PageTextPolicy.mayIndex(url, isPrivate: isPrivate, shieldsOffSites: settings.settings.shieldsOffSites) else { return }
        KnownIdeas.shared.remember(terms.map {
            ExplainedIdea(term: $0.term, meaning: $0.meaning, title: pageTitle ?? "", url: url, date: .now)
        })
        ideasChanged()
    }

    func clearIdeas() {
        guard let state = conveniencesIfMade else { return }
        for id in Set(state.ideaPages.keys).union(state.ideaTasks.keys) {
            if let webView = liveWebView(for: id) { Task { await IdeaScripts.clear(webView) } }
            state.forgetIdeas(id)
        }
    }

    // MARK: The card

    func ideaMessage(_ message: IdeaMessage, from webView: WKWebView) {
        guard helpers.knownIdeas, !isPrivate, let state = conveniencesIfMade else { return }
        // The page still follows the pointer under the card; while it's on the card, the card stays as it is.
        guard state.ideaCard?.isPointerInside != true else { return }
        switch message {
        case .left: closeIdeaCard()
        case .hovered(let key, let rect):
            guard studyIfMade?.explain == nil, let idea = KnownIdeas.shared.library.ideas[key],
                  let anchor = SelectionReader.windowRect(of: rect, in: webView) else { return }
            withMotion(motion) { state.ideaCard = IdeaCardState(idea: idea, anchor: anchor) }
        }
    }

    func ideaCardHovered(_ inside: Bool) {
        guard let state = conveniencesIfMade, state.ideaCard != nil else { return }
        state.ideaCard?.isPointerInside = inside
        if !inside { closeIdeaCard() }
    }

    func closeIdeaCard() {
        guard let state = conveniencesIfMade, state.ideaCard != nil else { return }
        withMotion(motion) { state.ideaCard = nil }
    }
}
