import AppKit
import BrowserCore
import DesignSystem
import WebEngine

extension BrowserWindowController {
    @objc func openCanvas(_ sender: Any?) { model.openBoard(.canvas) }
    @objc func openLiveTabs(_ sender: Any?) { model.openBoard(.liveTabs) }
    @objc func pinLiveTab(_ sender: Any?) { model.pickLiveTab() }

    @objc func sendToCanvas(_ sender: Any?) {
        guard let source = model.boardSource else { return }
        let file = SpaceBoards.canvas(model.spaceID)
        guard file.valid else { model.openBoard(.canvas); return }
        let size = model.hostWindow?.contentView?.bounds.size ?? CGSize(width: 900, height: 640)
        let center = CGPoint(x: max(150, (size.width - 240) / 2), y: size.height / 2 - 40)
        file.value.add(.website(source.url), title: source.title, at: center)
        model.openBoard(.canvas)
        file.save()
    }
}

extension BrowserWindowModel {
    var canUseBoards: Bool { !isPrivate && !isLockedOut && panicCover == nil && currentSpace != nil }

    func boardAllows(_ url: URL) -> Bool {
        guard canUseBoards, CanvasCard.accepts(url), let site = ForgetOnClose.site(for: url) else { return false }
        return !settings.settings.forgetOnCloseSites.contains(site)
    }

    var boardSource: (url: URL, title: String)? {
        guard appPage == nil, let tab = selectedTab, let url = tab.url, boardAllows(url) else { return nil }
        return (url, tab.displayTitle)
    }

    var canPickLiveTab: Bool {
        guard boardSource != nil, let tab = selectedTab else { return false }
        return liveWebView(for: tab.id) != nil
    }

    func openBoard(_ page: AppPage) {
        guard canUseBoards else { return }
        if livePickID != nil { stopWatchPick() }
        showAppPage(page)
    }

    func pickLiveTab() {
        if isPickingWatch { stopWatchPick(); return }
        guard let source = boardSource, let tab = selectedTab, let web = liveWebView(for: tab.id) else { return }
        let space = spaceID
        let file = SpaceBoards.live(space)
        guard file.valid, file.value.count < PageWatchSchedule.maxWatches else {
            showPageToolNote(file.error ?? "Remove a Live Tab first. You can pin up to 20.")
            return
        }
        stopZapping()
        let token = UUID()
        livePickID = token
        withMotion(motion) { watchPickTabID = tab.id }
        Task {
            let pick = await PageWatchScript.pick(in: web)
            guard livePickID == token else { return }
            livePickID = nil
            withMotion(motion) { watchPickTabID = nil }
            guard let pick, !pick.selector.isEmpty, selectedTab?.id == tab.id, spaceID == space,
                  boardSource?.url == source.url, web.url == source.url, file.valid else { return }
            if !file.value.contains(where: { $0.reading.url == source.url && $0.reading.selector == pick.selector }) {
                file.value.append(LiveTab(url: source.url, title: source.title, selector: pick.selector, text: pick.text))
                file.save()
            }
            NotificationCenter.default.post(name: SpaceBoards.pinned, object: space)
            showPageToolNote(file.error ?? "Pinned in Live Tabs")
            if !settings.settings.layout.isSidebar || isSidebarCompact || !isSidebarVisible { openBoard(.liveTabs) }
        }
    }

    func refreshLiveTab(_ pin: LiveTab, in file: SpaceFile<[LiveTab]>, force: Bool = false) async {
        let space = spaceID
        let url = pin.reading.url
        guard file.valid, file.checking == nil, boardAllows(url), !pin.paused,
              file === SpaceBoards.live(space), file.value.contains(pin) else { return }
        let web = store.tabs.lazy.filter { $0.url == url }.compactMap { self.liveWebView(for: $0.id) }.first
        guard force || pin.due(open: web != nil, now: .now) else { return }
        file.checking = pin.id
        defer { file.checking = nil }
        let value: String?
        if let web {
            value = await PageWatchScript.read(pin.reading.selector, in: web, matching: url)
        } else {
            value = await PageWatchChecker.read(url, selector: pin.reading.selector, profile: profile,
                                                timeout: .seconds(15), requireSameURL: true)
        }
        guard !Task.isCancelled, file.valid, spaceID == space, boardAllows(url),
              let index = file.value.firstIndex(of: pin) else { return }
        file.value[index].update(value, fetched: web == nil)
        if web == nil || file.value[index].reading.lastValue != pin.reading.lastValue
            || (pin.reading.failures == 0) != (value != nil) { file.save() }
    }
}
