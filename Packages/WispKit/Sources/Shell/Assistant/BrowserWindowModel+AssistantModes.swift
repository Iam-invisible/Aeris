import Assistant
import BrowserCore
import DesignSystem
import Foundation
import Reader

/// The assistant features that can run on their own or when asked (Settings ▸ Tools ▸ Assistant):
/// tab names, Reader's summary card, and the "tidy this Space?" prompt. Each checks its mode first, so a
/// feature that's off, or left to "when I ask", never calls the model by itself.
extension BrowserWindowModel {
    // MARK: Tab names

    func startRenaming(_ tabID: UUID) {
        renamingTabID = tabID
    }

    /// The name typed in Rename Tab… (empty goes back to the page's title).
    func finishRenaming(_ text: String) {
        defer { renamingTabID = nil }
        guard let id = renamingTabID, let tab = tab(withID: id) else { return }
        tab.rename(to: TabNaming.typed(text), automatic: false)
        sessionChanged()
    }

    func resetTabName(_ tabID: UUID) {
        guard let tab = tab(withID: tabID) else { return }
        tab.rename(to: nil, automatic: false)
        sessionChanged()
    }

    /// Rename with Assistant: the name stays like one the user typed.
    func nameTabWithAssistant(_ tabID: UUID) {
        guard assistantMode(.tabNames) != .off, assistantIsAvailable, let tab = tab(withID: tabID),
              !isProtected(tab.url), !tab.title.isEmpty else { return }
        let title = tab.title
        Task {
            guard let name = await TabNameQueue.shared.shortName(for: title, host: tab.displayHost) else {
                showPageToolNote("The assistant couldn't find a shorter name.")
                return
            }
            guard !isProtected(tab.url), tab.title == title else { return }
            tab.rename(to: name, automatic: false)
            sessionChanged()
        }
    }

    /// After a page loads: give a long title a short name (automatic mode), or drop an automatic name that
    /// belonged to the previous page.
    func refreshAutomaticTabName(_ tab: BrowserTab) {
        let automatic = !isProtected(tab.url) && assistantMode(.tabNames) == .automatic
        let title = tab.title
        guard automatic, assistantIsAvailable, TabNaming.needsShortName(title) else {
            if tab.customTitleIsAutomatic {
                tab.rename(to: nil, automatic: false)
                sessionChanged()
            }
            return
        }
        guard tab.customTitle == nil || tab.customTitleIsAutomatic else { return } // the user named it
        if let known = TabNameQueue.shared.knownName(for: title) {
            // Asked before: no model call, and nothing to save when the name is already right.
            if tab.customTitle != known {
                tab.rename(to: known, automatic: true)
                sessionChanged()
            }
            return
        }
        Task {
            let name = await TabNameQueue.shared.shortName(for: title, host: tab.displayHost)
            guard !isProtected(tab.url), tab.title == title, tab.customTitle == nil || tab.customTitleIsAutomatic else { return }
            tab.rename(to: name, automatic: true)
            sessionChanged()
        }
    }

    /// When Tab names goes back to "off" or "when I ask", automatic names leave every tab in the window.
    func clearAutomaticTabNames() {
        let named = allTabs.filter(\.customTitleIsAutomatic)
        guard !named.isEmpty else { return }
        for tab in named { tab.rename(to: nil, automatic: false) }
        sessionChanged()
    }

    private func tab(withID id: UUID) -> BrowserTab? {
        allTabs.first { $0.id == id }
    }

    // MARK: Reader's summary card

    /// Starts the card when Reader opens on a page, if Page summaries is automatic.
    func startReaderSummary(for tab: BrowserTab) {
        guard assistantMode(.pageSummaries) == .automatic, assistantIsAvailable,
              !isProtected(tab.url), readerSummaries[tab.id] == nil, let webView = liveWebView(for: tab.id),
              !isProtected(webView.url) else { return }
        readerSummaries[tab.id] = .loading
        let id = tab.id
        readerSummaryTasks[id] = Task {
            let page = await PageReader.read(webView)
            guard !Task.isCancelled, readerArticles[id] != nil else { return }
            guard let page, !isProtected(page.url), !isProtected(webView.url) else {
                readerSummaries[id] = nil
                return
            }
            do {
                let text = try await PageSummarizer.summary(of: page)
                guard !Task.isCancelled, readerArticles[id] != nil else { return }
                readerSummaries[id] = .text(text)
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled, readerArticles[id] != nil else { return }
                readerSummaries[id] = .failed(PageSummarizer.message(for: error))
            }
            readerSummaryTasks[id] = nil
        }
    }

    /// Reader closed (or the page changed): stop writing its card and forget it.
    func endReaderSummary(for tabID: UUID) {
        readerSummaryTasks.removeValue(forKey: tabID)?.cancel()
        readerSummaries[tabID] = nil
    }

    // MARK: Tidy Tabs prompt

    /// After a tab is added to the current Space: offer Tidy Tabs once it's crowded (automatic mode).
    func considerOfferingTidyTabs() {
        let count = store.regularTabs.count
        let remembered = TidyNudge.remembered(tidyOfferedAt[spaceID], tabCount: count)
        tidyOfferedAt[spaceID] = remembered
        guard assistantMode(.tidyTabs) == .automatic, !offersTidyTabs, !showsTidyTabs,
              TidyNudge.shouldOffer(tabCount: count, lastOffered: remembered), assistantIsAvailable else { return }
        tidyOfferedAt[spaceID] = count
        withMotion(motion) { offersTidyTabs = true }
        let space = spaceID
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard let self, self.offersTidyTabs, self.spaceID == space else { return }
            withMotion(self.motion) { self.offersTidyTabs = false }
        }
    }

    func acceptTidyOffer() {
        withMotion(motion) { offersTidyTabs = false }
        showsTidyTabs = true
    }

    func dismissTidyOffer() {
        withMotion(motion) { offersTidyTabs = false }
    }
}
