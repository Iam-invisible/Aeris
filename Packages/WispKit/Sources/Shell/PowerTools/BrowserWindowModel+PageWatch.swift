import BrowserCore
import DesignSystem
import Foundation
import WebEngine

/// Page watch in a window: pick part of the selected page, and Wisp checks it in the background.
extension BrowserWindowModel {
    var isPickingWatch: Bool { watchPickTabID != nil && watchPickTabID == selectedTab?.id }

    var canWatchSelectedPage: Bool {
        guard isEnabled(.pageWatch), !isPrivate, pageWatchesProvider != nil, let tab = selectedTab,
              ["http", "https"].contains(tab.url?.scheme?.lowercased()) else { return false }
        return liveWebView(for: tab.id) != nil
    }

    /// "Watch Part of Page…": the next click on the page picks what to watch.
    func watchPartOfPage() {
        guard canWatchSelectedPage, let tab = selectedTab, let url = tab.url, let webView = liveWebView(for: tab.id),
              let store = pageWatchesProvider?() else { return }
        if isPickingWatch { stopWatchPick(); return }
        guard !store.isFull else {
            showPageToolNote("You're watching \(PageWatchSchedule.maxWatches) things already. Remove one in Settings.")
            return
        }
        stopZapping()
        let id = tab.id
        withMotion(motion) { watchPickTabID = id }
        Task {
            let pick = await PageWatchScript.pick(in: webView)
            guard watchPickTabID == id, livePickID == nil else { return }
            withMotion(motion) { watchPickTabID = nil }
            guard let pick else { return }
            let text = PageWatchText.normalized(pick.text)
            guard !text.isEmpty, store.add(url: url, title: self.tab(id)?.title ?? "", pick: pick) != nil else { return }
            let shown = text.count > 40 ? String(text.prefix(40)) + "…" : text
            showPageToolNote("Watching “\(shown)”. You'll get a notification when it changes.")
        }
    }

    func stopWatchPick() {
        guard let id = watchPickTabID else { return }
        livePickID = nil
        withMotion(motion) { watchPickTabID = nil }
        if let webView = liveWebView(for: id) { Task { await PageWatchScript.stop(in: webView) } }
    }
}
