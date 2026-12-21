import AppKit
import BrowserCore
import Coursework
import DesignSystem
import LiveText
import MediaControls
import PageMemory
import WebEngine
import WebKit

/// The everyday helpers in one window: link peek by long-press, picture in picture when you switch away, one sound
/// at a time, typed text and reading positions offered back, highlights, "Where did I read that?", citations, due
/// dates, text in images and inline answers. Each checks its switch first and makes nothing until it's used.
extension BrowserWindowModel {
    var conveniences: ConveniencesWindowState {
        if let state = conveniencesStorage as? ConveniencesWindowState { return state }
        let state = ConveniencesWindowState()
        conveniencesStorage = state
        return state
    }

    var conveniencesIfMade: ConveniencesWindowState? { conveniencesStorage as? ConveniencesWindowState }

    var helpers: ConvenienceSettings { settings.settings.conveniences }

    /// Whether a web view belongs to one of this window's tabs (or its Peek).
    func ownsWebView(_ webView: WKWebView) -> Bool {
        peekWebView === webView || tabID(for: webView) != nil
    }

    func tabID(for webView: WKWebView) -> UUID? {
        allTabs.first { liveWebView(for: $0.id) === webView }?.id
    }

    // MARK: Link peek by long-press

    func peekFromLongPress(_ url: URL, in webView: WKWebView) {
        guard helpers.peekOnLongPress, peekWebView !== webView, let id = tabID(for: webView),
              let controller = existingController(for: id) else { return }
        openPeek(url, profile: controller.profile)
    }

    // MARK: Picture in picture and one sound at a time

    /// A tab started making sound: watch tab switches from now on (for picture in picture), and pause the others
    /// once it has kept playing for a moment.
    func tabStartedPlaying(_ tab: BrowserTab) {
        guard isEnabled(.media) else { return }
        if helpers.autoPictureInPicture { observeSelectionForPictureInPicture() }
        guard helpers.oneMediaAtATime, !tab.isMuted else { return }
        let state = conveniences
        state.startTasks[tab.id]?.cancel()
        state.startTasks[tab.id] = Task { [weak self, weak tab] in
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled, let self, let tab, tab.isAudible else { return }
            self.conveniences.startTasks[tab.id] = nil
            self.pauseOtherMedia(than: tab.id)
        }
    }

    private func pauseOtherMedia(than playing: UUID) {
        for model in Conveniences.shared.windows() {
            for other in model.allTabs where other.id != playing && other.isAudible && !other.isMuted {
                if model.videoWindowTabID == other.id {
                    model.returnVideoWindow(pause: true, select: false)
                    continue
                }
                guard let webView = model.liveWebView(for: other.id),
                      webView.cameraCaptureState == .none, webView.microphoneCaptureState == .none else { continue }
                let floated = model.conveniencesIfMade?.floatedTabs.remove(other.id) != nil
                Task {
                    if floated { await AutoPictureInPicture.bringBack(in: webView) }
                    await AutoPictureInPicture.pauseMedia(in: webView)
                }
            }
        }
    }

    private func observeSelectionForPictureInPicture() {
        let state = conveniences
        guard !state.isObservingSelection else { return }
        state.isObservingSelection = true
        state.lastSelectedID = selectedTab?.id
        trackSelection()
    }

    private func trackSelection() {
        withObservationTracking {
            _ = selectedTab?.id
        } onChange: { [weak self] in
            Task { @MainActor [weak self] in
                self?.selectionChanged()
                self?.trackSelection()
            }
        }
    }

    private func selectionChanged() {
        let state = conveniences
        let new = selectedTab?.id
        let old = state.lastSelectedID
        state.lastSelectedID = new
        guard old != new else { return }
        returnAutomaticVideoWindow(ifShowing: new)
        // Back on a tab whose video floated: put it back in the page.
        if let new, state.floatedTabs.remove(new) != nil, let webView = liveWebView(for: new) {
            Task { await AutoPictureInPicture.bringBack(in: webView) }
        }
        guard helpers.autoPictureInPicture, isEnabled(.media), let old, !isVisible(old), let tab = tab(old),
              tab.isAudible, !tab.isMuted, let webView = liveWebView(for: old) else { return }
        if helpers.floatingVideo == .wisp {
            Task { await openVideoWindow(for: old, automatic: true) }
            return
        }
        Task {
            if await AutoPictureInPicture.floatPlayingVideo(in: webView) { state.floatedTabs.insert(old) }
        }
    }

    // MARK: Page lifecycle

    func conveniencesDidCommitPage(_ tab: BrowserTab) {
        guard let state = conveniencesIfMade else { return }
        state.typedTextOffers[tab.id] = nil
        state.readingOffers[tab.id] = nil
        state.dueDateOffers[tab.id] = nil
        state.forgetIdeas(tab.id)
        state.dwellTasks.removeValue(forKey: tab.id)?.cancel()
        if state.citation != nil, selectedTab?.id == tab.id { state.citation = nil }
        if state.liveText != nil, selectedTab?.id == tab.id { LiveTextOverlay.shared.dismiss() }
    }

    func conveniencesDidFinishPage(_ tab: BrowserTab) {
        guard !isPrivate, let url = tab.url, let page = PageKey.key(for: url) else { return }
        let helpers = helpers
        if helpers.keepTypedText {
            // The vault opens in the background (its Keychain read can wait on a prompt), so the offer comes a
            // moment later, and only if the tab is still on this page.
            let tabID = tab.id
            Task { [weak self] in
                let drafts = await Conveniences.shared.vault.drafts(for: page)
                guard let self, !drafts.isEmpty, self.tab(tabID)?.url == url else { return }
                self.conveniences.typedTextOffers[tabID] = TypedTextOffer(url: url, drafts: drafts)
            }
        }
        if helpers.readingPositions, let position = Conveniences.shared.positions.value.offer(for: page, now: .now) {
            conveniences.readingOffers[tab.id] = ReadingOffer(url: url, position: position)
        }
        if helpers.highlights, isEnabled(.notes), UserDefaults.standard.bool(forKey: Self.madeHighlightsKey),
           let notes = powerTools?.notes, let webView = liveWebView(for: tab.id) {
            let saved = notes.highlights(for: page)
            if !saved.isEmpty {
                Task {
                    let found = await PageMemoryScripts.show(saved, in: webView)
                    // Pages that draw their text late get a second look.
                    if found < saved.count {
                        try? await Task.sleep(for: .seconds(2.5))
                        guard tab.url == url else { return }
                        await PageMemoryScripts.show(saved, in: webView)
                    }
                }
            }
        }
        if helpers.dueDates, DueDatePages.isCoursePage(url: url, title: tab.title),
           conveniencesIfMade?.dismissedDueDatePages.contains(page) != true {
            scanDueDates(tab, url: url)
        }
        if isVisible(tab.id) {
            startReadingTimer(tab)
            findIdeas(in: tab)
        }
    }

    /// A tab came into view: its page starts counting toward "Where did I read that?".
    func conveniencesTabShown(_ id: UUID) {
        // Text from a picture on the tab you left doesn't follow you.
        if conveniencesIfMade?.liveText != nil { LiveTextOverlay.shared.dismiss() }
        conveniencesIfMade?.ideaCard = nil
        guard let tab = tab(id), !tab.isLoading else { return }
        startReadingTimer(tab)
        findIdeas(in: tab)
    }

    func conveniencesWillTearDown(_ webView: WKWebView, for tab: BrowserTab) {
        conveniencesIfMade?.forget(tab.id)
    }

    static let madeHighlightsKey = "wisp.madeHighlights"

    // MARK: Messages from pages

    func pageMemoryMessage(_ message: PageMemoryMessage, from webView: WKWebView, url: URL) {
        guard !isPrivate, let page = PageKey.key(for: url) else { return }
        switch message {
        case .typed(let field, let label, let text, let info):
            guard helpers.keepTypedText, !TypedTextPolicy.isSensitive(info) else { return }
            Conveniences.shared.vault.save(page: page, field: field, label: label, text: text)
            if let id = tabID(for: webView) { existingController(for: id)?.keepsTypedText = true }
        case .submitted(let fields):
            guard helpers.keepTypedText else { return }
            Conveniences.shared.vault.remove(page: page, fields: fields)
        case .scrolled(let y, let height, let viewport):
            guard helpers.readingPositions else { return }
            let title = tabID(for: webView).flatMap { tab($0)?.title } ?? ""
            Conveniences.shared.positions.change {
                $0.record(page: page, title: title, scrollY: y, scrollHeight: height, viewport: viewport, at: .now)
            }
            if let id = tabID(for: webView), conveniencesIfMade?.readingOffers[id] != nil, y > viewport {
                // Scrolling on your own answers the chip.
                conveniences.readingOffers[id] = nil
            }
        case .highlighted(let id, let quote):
            guard let notes = powerTools?.notes else { return }
            let title = tabID(for: webView).flatMap { tab($0)?.title } ?? webView.title ?? ""
            notes.addHighlight(Highlight(id: id, quote: quote, created: .now), page: page, url: url, title: title)
            UserDefaults.standard.set(true, forKey: Self.madeHighlightsKey)
            recordDiscovery { $0.markUsed(.highlights) }
            ideasChanged()
        case .unhighlighted(let id):
            powerTools?.notes.removeHighlight(id, page: page)
        case .menuTarget(let id):
            ConvenienceMenu.shared.clickedHighlight = id.map { (ObjectIdentifier(webView), $0) }
        }
    }

    // MARK: Typed text

    func restoreTypedText(_ tabID: UUID) {
        guard let offer = conveniencesIfMade?.typedTextOffers[tabID], let webView = liveWebView(for: tabID) else { return }
        conveniences.typedTextOffers[tabID] = nil
        Task {
            let count = await PageMemoryScripts.restore(offer.drafts, in: webView)
            if count == 0 {
                // The field isn't there any more (or isn't empty): hand the text over instead.
                let text = offer.drafts.map(\.text).joined(separator: "\n\n")
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(text, forType: .string)
                showPageToolNote("Couldn't find the box, so it's copied. Paste it with ⌘V.")
            } else {
                showPageToolNote(count == 1 ? "Put back" : "Put back in \(count) fields")
            }
        }
    }

    func discardTypedText(_ tabID: UUID) {
        guard let offer = conveniencesIfMade?.typedTextOffers[tabID], let page = PageKey.key(for: offer.url) else { return }
        conveniences.typedTextOffers[tabID] = nil
        Conveniences.shared.vault.remove(page: page)
    }

    // MARK: Reading positions

    func continueReading(_ tabID: UUID) {
        guard let offer = conveniencesIfMade?.readingOffers[tabID], let webView = liveWebView(for: tabID) else { return }
        conveniences.readingOffers[tabID] = nil
        Task { await PageMemoryScripts.scroll(to: offer.position.fraction, in: webView) }
    }

    func dismissReadingOffer(_ tabID: UUID) {
        conveniencesIfMade?.readingOffers[tabID] = nil
    }

    // MARK: Highlights

    func highlightSelection(in webView: WKWebView) {
        Task {
            if await !PageMemoryScripts.highlightSelection(in: webView) { showPageToolNote("Select some text to highlight.") }
        }
    }

    func removeHighlight(_ id: UUID, in webView: WKWebView) {
        Task {
            await PageMemoryScripts.remove(id, in: webView)
            if let url = webView.url, let page = PageKey.key(for: url) { powerTools?.notes.removeHighlight(id, page: page) }
        }
    }

    /// Removes a highlight from Notes, and from the page if it's open in this window.
    func deleteHighlight(_ id: UUID, page: String) {
        powerTools?.notes.removeHighlight(id, page: page)
        for tab in allTabs {
            guard let url = tab.url, PageKey.key(for: url) == page, let webView = liveWebView(for: tab.id) else { continue }
            Task { await PageMemoryScripts.remove(id, in: webView) }
        }
    }

    // MARK: Where did I read that?

    private func startReadingTimer(_ tab: BrowserTab) {
        guard helpers.pageTextSearch, !isPrivate, let url = tab.url,
              PageTextPolicy.mayIndex(url, isPrivate: isPrivate, shieldsOffSites: settings.settings.shieldsOffSites) else { return }
        let state = conveniences
        guard state.indexedPages[tab.id] != url else { return }
        state.dwellTasks[tab.id]?.cancel()
        state.dwellTasks[tab.id] = Task { [weak self, weak tab] in
            try? await Task.sleep(for: PageTextPolicy.dwell)
            guard !Task.isCancelled, let self, let tab, tab.url == url, self.isVisible(tab.id),
                  let webView = self.liveWebView(for: tab.id) else { return }
            state.dwellTasks[tab.id] = nil
            guard let page = await PageTextReader.text(of: webView), tab.url == url,
                  let body = PageTextPolicy.indexableText(page.text) else { return }
            state.indexedPages[tab.id] = url
            let database = self.library.database
            let title = page.title.isEmpty ? tab.title : page.title
            Task.detached(priority: .utility) {
                try? await database?.indexPageText(url: url, title: title, body: body)
            }
        }
    }

    func pageTextMatches(for text: String) async -> [PageTextMatch] {
        guard helpers.pageTextSearch, !isPrivate, text.count >= 3, !text.hasPrefix("!"), !text.hasPrefix("/") else { return [] }
        return (try? await library.database?.searchPageText(text, limit: 3)) ?? []
    }

    // MARK: Inline answers and command bar rows

    func conveniencesCommandRows(_ rows: [CommandSuggestion]) -> [CommandSuggestion] {
        var rows = rows
        let text = commandBar.effectiveText
        if helpers.inlineAnswers {
            let rates = InlineAnswers.wantsCurrencyRates(text)
                ? Conveniences.shared.currencyRates { [weak self] in self?.commandBar.answersRevision += 1 }
                : nil
            if let answer = InlineAnswers.answer(for: text, rates: rates) { rows.insert(.answer(answer), at: 0) }
        }
        let shown = Set(rows.compactMap { row -> String? in
            switch row {
            case .open(let url), .page(let url, _, _): URLInputResolver.normalizedKey(url)
            default: nil
            }
        })
        let reads = commandBar.pageMatches.filter { !shown.contains(URLInputResolver.normalizedKey($0.url)) }
        if !reads.isEmpty {
            rows = Array(rows.prefix(9 - min(reads.count, 2))) + reads.prefix(2).map { .readPage($0) }
        }
        return rows
    }

    func copyInlineAnswer(_ answer: InlineAnswer) {
        guard !answer.copyText.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(answer.copyText, forType: .string)
        showPageToolNote("Copied \(answer.result)")
    }

    // MARK: Cite this page

    var canCite: Bool { helpers.citations && selectedTab?.url != nil && appPage == nil }

    func citeSelectedPage() {
        guard helpers.citations, let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        Task {
            guard let metadata = await CourseworkPage.metadata(of: webView) else {
                showPageToolNote("This page can't be cited.")
                return
            }
            let source = CitationMetadata.source(from: metadata, accessed: .now)
            withMotion(motion) { conveniences.citation = CitationCardState(source: source, style: helpers.citationStyle) }
        }
    }

    func setCitationStyle(_ style: CitationStyle) {
        conveniencesIfMade?.citation?.style = style
        settings.update { $0.conveniences.citationStyle = style }
    }

    func copyCitation() {
        guard let card = conveniencesIfMade?.citation else { return }
        let text = CitationFormatter.format(card.source, style: card.style)
        let board = NSPasteboard.general
        board.clearContents()
        board.declareTypes([.html, .string], owner: nil)
        board.setString(text.html, forType: .html)
        board.setString(text.plain, forType: .string)
        withMotion(motion) { conveniences.citation = nil }
        showPageToolNote("\(card.style.displayName) citation copied")
    }

    func closeCitation() {
        withMotion(motion) { conveniencesIfMade?.citation = nil }
    }

    // MARK: Due dates

    var canFindDueDates: Bool { helpers.dueDates && selectedTab?.url != nil && appPage == nil }

    private func scanDueDates(_ tab: BrowserTab, url: URL, reportEmpty: Bool = false) {
        guard let webView = liveWebView(for: tab.id) else { return }
        Task {
            // Learning sites fill their lists in after the page loads.
            if !reportEmpty { try? await Task.sleep(for: .seconds(1.5)) }
            guard tab.url == url, let text = await CourseworkPage.text(of: webView) else { return }
            let added = Conveniences.shared.dueDates
            let items = DueDateParser.items(in: text, url: url, now: .now).filter { !(added?.contains($0) ?? false) }
            guard tab.url == url else { return }
            if items.isEmpty {
                if reportEmpty { showPageToolNote("No upcoming due dates on this page.") }
                return
            }
            withMotion(motion) { conveniences.dueDateOffers[tab.id] = DueDateOffer(url: url, items: Array(items.prefix(12))) }
        }
    }

    /// The tool finder's "Find due dates": looks at the page in front even if it isn't a course site.
    func findDueDatesOnSelectedPage() {
        guard helpers.dueDates, let tab = selectedTab, let url = tab.url else { return }
        scanDueDates(tab, url: url, reportEmpty: true)
    }

    func addDueDates(_ items: [DueDateItem], from tabID: UUID) {
        let target = helpers.dueDateTarget
        Task {
            let outcome = await Conveniences.shared.adder.add(items, to: target)
            switch outcome {
            case .added(let count):
                Conveniences.shared.rememberDueDates(items)
                if let offer = conveniencesIfMade?.dueDateOffers[tabID] {
                    let left = offer.items.filter { !items.contains($0) }
                    withMotion(motion) {
                        conveniences.dueDateOffers[tabID] = left.isEmpty ? nil : DueDateOffer(url: offer.url, items: left)
                    }
                }
                showPageToolNote(count == 1 ? "Added to \(target.displayName)" : "Added \(count) to \(target.displayName)")
            case .denied:
                showPageToolNote("\(Brand.name) needs access to \(target.displayName). Turn it on in System Settings ▸ Privacy.")
            case .failed:
                showPageToolNote("Couldn't add to \(target.displayName).")
            }
        }
    }

    func dismissDueDates(_ tabID: UUID) {
        if let url = conveniencesIfMade?.dueDateOffers[tabID]?.url, let page = PageKey.key(for: url) {
            conveniences.dismissedDueDatePages.insert(page)
        }
        withMotion(motion) { conveniencesIfMade?.dueDateOffers[tabID] = nil }
    }

    // MARK: Text in images

    func selectTextInImage(at point: CGPoint, in webView: WKWebView) {
        guard helpers.liveText else { return }
        LiveTextOverlay.shared.onChange = { [weak self] text in
            guard let self else { return }
            withMotion(self.motion) {
                self.conveniences.liveTextSelectable = LiveTextOverlay.shared.isSelectable
                self.conveniences.liveText = text
            }
        }
        Task {
            switch await LiveTextOverlay.shared.show(at: point, in: webView) {
            case .shown, .textOnly: break
            case .noText: showPageToolNote("No text found in this picture.")
            case .unsupported: showPageToolNote("Text in images needs a Mac with Live Text.")
            case .failed: showPageToolNote("Couldn't read this picture.")
            }
        }
    }
}

extension BrowserWindowModel {
    /// The tool finder's "Highlights": Notes, on its Highlights tab (or a hint when there are none yet).
    func showHighlightsInNotes() {
        guard let notes = powerTools?.notes else { return }
        guard !notes.highlightPages.isEmpty else {
            showPageToolNote("Select text on a page and press H to highlight it.")
            return
        }
        conveniences.highlightsRequest += 1
        setDiscreet(false) // The card has no room for the list.
        if sidePanel != .notes { toggleSidePanel(.notes) }
    }
}

extension BrowserWindowModel {
    /// Takes away the text-in-picture overlay.
    func closeLiveText() {
        LiveTextOverlay.shared.dismiss()
    }
}
