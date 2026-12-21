import AppKit
import BrowserCore
import DesignSystem
import WebEngine
import WebKit

extension BrowserWindowController {
    @objc func renameCurrent(_ sender: Any?) {
        if let id = model.store.selectedID { model.startRenaming(id) }
    }

    @objc func decorateCurrent(_ sender: Any?) {
        if let id = model.store.selectedID { model.everydaySheet = .mark(id) }
    }

    @objc func closeDuplicates(_ sender: Any?) { Task { await model.closeDuplicates() } }
    @objc func copySelectedList(_ sender: Any?) { model.copyTabs(model.pickedTabs, markdown: false) }
    @objc func copySelectedMarkdown(_ sender: Any?) { model.copyTabs(model.pickedTabs, markdown: true) }
    @objc func sortByDomain(_ sender: Any?) { model.sort(.domain) }
    @objc func sortByAge(_ sender: Any?) { model.sort(.oldest) }
    @objc func sortByNewest(_ sender: Any?) { model.sort(.newest) }
    @objc func sortByMemory(_ sender: Any?) { model.sort(.memory) }
    @objc func showCalculator(_ sender: Any?) { model.everydaySheet = .calculator }
    @objc func showRightClickOptions(_ sender: Any?) { model.everydaySheet = .menu }
    @objc func scheduleFile(_ sender: Any?) { model.everydaySheet = .downloads(model.selectedTab?.url) }
    @objc func exportWorkspace(_ sender: Any?) { model.exportWorkspace() }
    @objc func importWorkspace(_ sender: Any?) { model.importWorkspace() }
    @objc func duplicateCurrent(_ sender: Any?) { if let id = model.store.selectedID { model.duplicate(id) } }
    @objc func pinCurrent(_ sender: Any?) { if let id = model.store.selectedID { model.togglePin(id) } }
}

extension BrowserWindowModel {
    var pickedTabs: [UUID] {
        store.multiSelection.isEmpty ? [store.selectedID].compactMap { $0 } : store.multiSelectedIDs
    }

    func copyTabs(_ ids: [UUID], markdown: Bool) {
        guard !isLockedOut, panicCover == nil else { return }
        let list = store.formattedLinks(ids, clean: settings.settings.cleanLinks, markdown: markdown)
        guard !list.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(list, forType: .string)
        showPageToolNote(markdown ? "Markdown copied" : "Tab list copied")
    }

    /// Sleeping may preserve edited fields. Closing a duplicate should leave those pages alone.
    private func safeToClose(_ tab: BrowserTab) async -> Bool {
        guard !(await isBusy(tab.id)) else { return false }
        return !(await mayLoseInput(tab))
    }

    func closeDuplicates() async {
        let owner = store
        var count = 0
        for id in owner.duplicateCandidates() {
            guard let tab = owner.tab(id), let url = tab.url, videoWindowTabID != id, !isVisible(id),
                  !isLockedOut, panicCover == nil, await safeToClose(tab),
                  store === owner, tab.url == url, !isLockedOut, panicCover == nil,
                  !isVisible(id), videoWindowTabID != id, owner.duplicateCandidates().contains(id) else { continue }
            close(id)
            count += 1
        }
        showPageToolNote(count == 0 ? "No idle duplicates to close" : "Closed \(count) duplicate \(count == 1 ? "tab" : "tabs")")
    }

    func sort(_ order: TabSort) {
        let owner = store
        Task {
            var bytes: [UUID: UInt64] = [:]
            if order == .memory {
                let pages = allTabs.compactMap { tab in liveWebView(for: tab.id)?.wispWebProcessID.map { (tab.id, $0) } }
                let groups = Dictionary(grouping: pages, by: { $0.1 })
                bytes = await Task.detached(priority: .userInitiated) {
                    var result: [UUID: UInt64] = [:]
                    for (pid, tabs) in groups {
                        guard let sample = ProcessSampler.sample(pid) else { continue }
                        for tab in tabs { result[tab.0] = sample.footprint / UInt64(tabs.count) }
                    }
                    return result
                }.value
            }
            guard store === owner, !isLockedOut, panicCover == nil else { return }
            withMotion(motion) { owner.sortTabs(order, bytes: bytes) }
            sessionChanged()
            if order == .memory {
                showPageToolNote(bytes.isEmpty ? "No page memory readings available" : "Largest pages first · shared memory divided between tabs")
            }
        }
    }

    /// Only a Boolean comes back from each loaded page. No background index or network requests.
    func searchTabContents() async {
        let query = overviewQuery
        let words = query.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty, query.count <= 256 else { searchingContents = false; return }
        searchingContents = true
        defer { if overviewQuery == query { searchingContents = false } }
        do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
        let owner = store
        if !isPrivate, helpers.pageTextSearch, query.count >= 3, owner.tabs.contains(where: { $0.isSleeping }) {
            let matches = (try? await library.database?.searchPageText(query, limit: 250)) ?? []
            guard !Task.isCancelled, overviewQuery == query, showsOverview, store === owner,
                  !isLockedOut, panicCover == nil, helpers.pageTextSearch else { return }
            let urls = Set(matches.map(\.url))
            for tab in owner.tabs where tab.isSleeping {
                if let url = tab.url, urls.contains(url), !isProtected(url) { overviewMatches.insert(tab.id) }
            }
        }
        for tab in owner.tabs {
            guard !Task.isCancelled, showsOverview, overviewQuery == query, !isLockedOut, panicCover == nil,
                  store === owner else { return }
            guard let web = liveWebView(for: tab.id), !isProtected(tab.url), !isProtected(web.url) else { continue }
            let url = web.url
            let found = try? await web.callAsyncJavaScript("""
                const body = document.body?.innerText?.toLowerCase() || '';
                return words.every(word => body.includes(word));
                """, arguments: ["words": words], in: nil, contentWorld: .defaultClient)
            if found as? Bool == true, !Task.isCancelled, showsOverview, overviewQuery == query,
               web.url == url, !isProtected(url), !isLockedOut, panicCover == nil, store === owner {
                overviewMatches.insert(tab.id)
            }
        }
    }

    func openSplitLink(_ url: URL, beside web: WKWebView, left: Bool) {
        guard !isLockedOut, panicCover == nil, CanvasCard.accepts(url),
              let source = store.tabs.first(where: { liveWebView(for: $0.id) === web }) else { return }
        select(source.id)
        let tab = openNewTab(url: url, select: false, placement: .after(source.id))
        openInSplit(tab.id, onLeft: left)
    }
}
