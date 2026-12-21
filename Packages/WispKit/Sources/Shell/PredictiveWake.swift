import AppKit
import BrowserCore
import WebEngine

extension BrowserWindowModel {
    /// Warm just the JPEG on pointer entry. Even with prediction off, clicking needn't wait for disk I/O.
    func prepareSleepingTab(_ tab: BrowserTab) async {
        guard !isProtected(tab.url), tab.isSleeping, !isLockedOut, panicCover == nil, !isVisible(tab.id) else { return }
        let space = spaceID
        let url = tab.url
        if tab.sleepSnapshotIsStored, tab.sleepSnapshot == nil {
            let data = await SleepSnapshotStore.shared.readAsync(for: tab.id)
            guard !Task.isCancelled, !isProtected(tab.url), tab.isSleeping, space == spaceID, !isLockedOut, panicCover == nil else { return }
            tab.sleepSnapshot = data
        }
        guard settings.settings.predictiveWake else { return }
        do { try await Task.sleep(for: PerformancePolicy.hoverDelay) } catch { return }
        guard !Task.isCancelled, spaceID == space, store.tab(tab.id) === tab, tab.url == url,
              hostWindow?.isKeyWindow == true, appPage == nil, canUseBoards,
              !isVisible(tab.id), tab.isSleeping, !tab.isLoading, liveWebView(for: tab.id) == nil,
              draggingTabID == nil, draggingFolderID == nil, !commandBar.isPresented,
              let url, url.scheme == "https", boardAllows(url) else { return }
        let prefs = settings.settings
        var limited = prefs.memoryBudget != .off &&
            (performance?.memoryBudget != prefs.memoryBudget.bytes || performance?.gaugeLevel != .comfortable)
        if let limit = currentSpace?.memoryBudget.bytes {
            let used = performance?.spaceBytes[space] ?? 0
            limited = limited || MemoryBudgetPolicy.level(used: used, budget: limit) != .comfortable
        }
        guard PerformancePolicy.canPredict(enabled: prefs.predictiveWake, prefetch: prefs.prefetch,
                                           conditions: systemConditions(), isPrivate: isPrivate, nearBudget: limited) else { return }
        if let predictedTab, liveWebView(for: predictedTab) != nil, !isVisible(predictedTab) { return }
        predictedTab = tab.id
        let activated = tab.lastActivated
        controller(for: tab).ensureWebView()
        // Give an unused prediction back, but never interrupt a page the user visited, edited or started playing.
        Task { [weak self, weak tab] in
            try? await Task.sleep(for: .seconds(15))
            guard let self, let tab, self.predictedTab == tab.id else { return }
            defer { self.predictedTab = nil }
            guard tab.lastActivated == activated, !self.isVisible(tab.id) else { return }
            await self.sleepTab(tab.id)
        }
    }
}
