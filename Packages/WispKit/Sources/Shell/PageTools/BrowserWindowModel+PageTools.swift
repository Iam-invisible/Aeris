import AppKit
import BrowserCore
import DarkMode
import DesignSystem
import MediaControls
import MiniPlayer
import PageTranslation
import Reader
import Screenshots
import WebEngine
import WebKit

/// The page tools (Reader, translation, dark mode per site, sound, picture in picture, screenshots) for
/// the window's selected tab. Each one checks its on/off switch in Settings ▸ Tools first, so a feature
/// that's off does nothing and creates nothing.
extension BrowserWindowModel {
    func isEnabled(_ feature: BrowserFeature) -> Bool { settings.settings.isEnabled(feature) }

    /// Shows a short note over the page for a couple of seconds.
    func showPageToolNote(_ text: String) {
        pageToolNoteTask?.cancel()
        withMotion(motion) { pageToolNote = text }
        pageToolNoteTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled, let self else { return }
            withMotion(self.motion) { self.pageToolNote = nil }
        }
    }

    // MARK: Reader

    var isReaderOpen: Bool { selectedTab.map { readerArticles[$0.id] != nil } ?? false }

    func toggleReader() {
        guard isEnabled(.reader), let tab = selectedTab else { return }
        if readerArticles[tab.id] != nil {
            withMotion(motion) { readerArticles[tab.id] = nil }
            endReaderSummary(for: tab.id)
            return
        }
        guard let webView = liveWebView(for: tab.id) else { return }
        let url = tab.url
        Task {
            do {
                let article = try await ReaderExtractor.extract(from: webView)
                guard tab.url == url else { return }
                withMotion(motion) { readerArticles[tab.id] = article }
                startReaderSummary(for: tab)
            } catch {
                showPageToolNote("This page can't be shown in Reader.")
            }
        }
    }

    func closeReader(for tabID: UUID) {
        withMotion(motion) { readerArticles[tabID] = nil }
        endReaderSummary(for: tabID)
    }

    /// A link clicked in Reader: ⌘-click opens a new tab, otherwise the tab leaves Reader and goes there.
    func openFromReader(_ url: URL, tabID: UUID) {
        if NSEvent.modifierFlags.contains(.command) {
            openNewTab(url: url, select: false)
            return
        }
        closeReader(for: tabID)
        existingController(for: tabID)?.load(url)
    }

    var readerStyle: ReaderStyle {
        get { settings.settings.readerStyle }
        set { settings.update { $0.readerStyle = newValue } }
    }

    // MARK: Translation

    /// Where the selected tab's translation stands (idle when the feature is off or nothing happened yet).
    var selectedTranslationState: PageTranslationState {
        guard let translation, let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return .idle }
        return translation.state(for: webView)
    }

    /// The selected page is in another language that can be translated.
    var canTranslateSelectedPage: Bool {
        isEnabled(.translate) && selectedTab?.pageLanguage != nil
    }

    func translatePage() {
        guard isEnabled(.translate), let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        let model = ensureTranslation()
        model.translate(webView, from: tab.pageLanguage.map(Locale.Language.init(identifier:)))
    }

    func showOriginalPage() {
        guard let translation, let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        translation.showOriginal(webView)
    }

    @discardableResult
    private func ensureTranslation() -> PageTranslationModel {
        if let translation { return translation }
        let model = PageTranslationModel()
        translation = model
        return model
    }

    // MARK: Dark mode

    /// The selected page's site, as dark mode's "off on this site" list stores it.
    var selectedDarkModeSite: String? {
        selectedTab?.url?.host().map(DarkPagesPolicy.site(for:))
    }

    var isDarkModeOffForSelectedSite: Bool {
        selectedDarkModeSite.map { settings.settings.darkPagesOffSites.contains($0) } ?? false
    }

    func setDarkPages(_ mode: DarkPagesMode) {
        guard isEnabled(.darkMode) else { return }
        settings.update { $0.darkPages = mode }
    }

    private static var looksDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    /// Whether dark mode is already darkening the page in front (or, with no page, websites in general).
    var darkPagesAreShowing: Bool {
        let current = settings.settings
        guard isEnabled(.darkMode) else { return false }
        guard hasPageInFront, let site = selectedDarkModeSite else {
            return current.darkPages == .always || (current.darkPages == .withSystem && Self.looksDark)
        }
        return DarkPagesPolicy.isDark(host: site, mode: current.darkPages, offSites: current.darkPagesOffSites,
                                      systemIsDark: Self.looksDark)
    }

    /// Found by name in search: whatever the setting was, the page in front changes, and a note says what happened.
    func toggleDarkPages() {
        guard isEnabled(.darkMode) else { return }
        let current = settings.settings
        let site = hasPageInFront ? selectedDarkModeSite : nil
        let systemIsDark = Self.looksDark
        let next = DarkPagesPolicy.toggled(host: site, mode: current.darkPages, offSites: current.darkPagesOffSites,
                                           systemIsDark: systemIsDark)
        settings.update {
            $0.darkPages = next.mode
            $0.darkPagesOffSites = next.offSites
        }
        showPageToolNote(darkPagesAreShowing ? "Websites are dark now" : site.map { "\($0) stays bright" } ?? "Websites are bright again")
    }

    func toggleDarkModeForSelectedSite() {
        guard isEnabled(.darkMode), let site = selectedDarkModeSite else { return }
        settings.update { settings in
            if settings.darkPagesOffSites.contains(site) {
                settings.darkPagesOffSites.remove(site)
            } else {
                settings.darkPagesOffSites.insert(site)
            }
        }
    }

    // MARK: Sound and picture in picture

    func toggleMute(_ tab: BrowserTab) {
        guard isEnabled(.media), TabAudio.isSupported else { return }
        tab.isMuted.toggle()
        if let webView = liveWebView(for: tab.id) { TabAudio.setMuted(tab.isMuted, in: webView) }
    }

    /// Sets a tab's own volume (0…1). Turning a muted tab up unmutes it.
    func setVolume(_ volume: Double, for tab: BrowserTab) {
        guard isEnabled(.media) else { return }
        let level = TabVolumeLevel.clamped(volume)
        if level > 0, tab.isMuted, TabAudio.isSupported { toggleMute(tab) }
        guard level != tab.volume else { return }
        tab.volume = level
        if let webView = liveWebView(for: tab.id) { Task { await TabVolume.apply(level, in: webView) } }
    }

    /// Tabs for the sound mixer, across every Space: playing, muted or turned down, in sidebar order.
    var soundMixerTabs: [BrowserTab] {
        guard isEnabled(.media) else { return [] }
        return allTabs.filter { TabVolumeLevel.belongsInMixer(isAudible: $0.isAudible, isMuted: $0.isMuted, volume: $0.volume) }
    }

    func togglePictureInPicture() {
        guard isEnabled(.media), let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        if helpers.floatingVideo == .wisp {
            toggleVideoWindow()
            return
        }
        Task {
            switch await PictureInPicture.toggle(in: webView) {
            case .entered, .exited: break
            case .noVideo: showPageToolNote("There's no video on this page.")
            case .notAllowed: showPageToolNote("This video can't play in picture in picture.")
            }
        }
    }

    // MARK: Screenshots

    enum CaptureKind { case area, visible, fullPage }

    func takeScreenshot(_ kind: CaptureKind) {
        guard isEnabled(.screenshots), let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        let original = webView.url
        func allowed() -> Bool {
            original == webView.url && !isProtected(original) && !isProtected(tab.url) && liveWebView(for: tab.id) === webView
        }
        guard allowed() else { return showPageToolNote("Screenshots are off for protected sites.") }
        let name = ScreenshotFileName.suggested(title: tab.title.isEmpty ? (tab.url?.host() ?? "Page") : tab.title)
        let motion = motion
        func capture(_ work: @escaping @MainActor () async throws -> CGImage) {
            Task {
                do {
                    guard allowed() else { return }
                    let image = try await work()
                    guard allowed() else { return }
                    AnnotationWindowController.show(image: image, suggestedName: name, motion: motion)
                } catch {
                    showPageToolNote("Couldn't take a screenshot of this page.")
                }
            }
        }
        switch kind {
        case .visible: capture { try await PageCapture.visibleArea(of: webView) }
        case .fullPage: capture { try await PageCapture.fullPage(of: webView) }
        case .area:
            AreaSelection.begin(over: webView) { rect in
                guard let rect else { return }
                capture { try await PageCapture.area(rect, of: webView) }
            }
        }
    }

    // MARK: Delegate hooks (called from the TabWebControllerDelegate conformance)

    func pageToolsDidCreate(_ webView: WKWebView, for tab: BrowserTab) {
        guard isEnabled(.media), TabAudio.isSupported else { return }
        audioObservers[tab.id]?.invalidate()
        audioObservers[tab.id] = TabAudio.observe(webView) { [weak self, weak tab] playing in
            guard let tab, tab.isAudible != playing else { return }
            tab.isAudible = playing
            if playing { self?.tabStartedPlaying(tab) }
        }
        if tab.isMuted { TabAudio.setMuted(true, in: webView) }
    }

    func pageToolsWillTearDown(_ webView: WKWebView, for tab: BrowserTab) {
        audioObservers.removeValue(forKey: tab.id)?.invalidate()
        miniPlayer?.forget(webView)
        translation?.reset(webView)
        tab.isAudible = false
        pendingPageChecks.remove(tab.id)
        // A closed or sleeping tab's Reader article (and summary) would otherwise stay in memory.
        if readerArticles[tab.id] != nil { readerArticles[tab.id] = nil }
        endReaderSummary(for: tab.id)
    }

    func pageToolsDidCommitPage(_ tab: BrowserTab) {
        applyVolume(to: tab)
        if readerArticles[tab.id] != nil { readerArticles[tab.id] = nil }
        endReaderSummary(for: tab.id)
        if let translation, let webView = liveWebView(for: tab.id) { translation.reset(webView) }
    }

    /// Looks at a page that just finished loading: can it open in Reader, and is it in another language?
    /// A page in a background tab (opened with ⌘-click, or loading while you look elsewhere) is checked when it's
    /// first shown instead.
    func pageToolsDidFinishPage(_ tab: BrowserTab) {
        if isVisible(tab.id) {
            pendingPageChecks.remove(tab.id)
            checkPage(tab, reader: isEnabled(.reader), language: isEnabled(.translate))
        } else {
            pendingPageChecks.insert(tab.id)
        }
        refreshAutomaticTabName(tab)
        // Again once loaded, for pages whose script set up its players before the first call arrived.
        applyVolume(to: tab)
    }

    /// A new page in a turned-down tab plays at the tab's level too.
    private func applyVolume(to tab: BrowserTab) {
        guard tab.volume < 1, isEnabled(.media), let webView = liveWebView(for: tab.id) else { return }
        let level = tab.volume
        Task { await TabVolume.apply(level, in: webView) }
    }

    /// A tab came into view (selected, in a split, or its Space shown): runs a check its page skipped.
    func pageToolsTabShown(_ id: UUID) {
        conveniencesTabShown(id)
        guard pendingPageChecks.remove(id) != nil, let tab = tab(id), !tab.isLoading else { return }
        checkPage(tab, reader: isEnabled(.reader), language: isEnabled(.translate))
    }

    private func checkPage(_ tab: BrowserTab, reader checksReader: Bool, language checksLanguage: Bool) {
        guard checksReader || checksLanguage, let webView = liveWebView(for: tab.id) else { return }
        let url = tab.url
        Task {
            if checksReader {
                let minutes = await ReaderExtractor.estimatedMinutes(webView)
                let readerable = minutes != nil
                guard tab.url == url else { return }
                tab.readingMinutes = minutes
                if tab.isReaderAvailable != readerable { tab.isReaderAvailable = readerable }
            }
            if checksLanguage {
                let model = ensureTranslation()
                guard let language = await model.detectLanguage(in: webView), tab.url == url else { return }
                let translatable = await model.canTranslate(from: language)
                guard tab.url == url else { return }
                tab.pageLanguage = translatable ? language.maximalIdentifier : nil
            }
        }
    }

    /// Stops watching sound in every tab (the Audio feature was turned off).
    func stopAudioObservers() {
        for observer in audioObservers.values { observer.invalidate() }
        audioObservers.removeAll()
        for tab in allTabs where tab.isAudible || tab.isMuted {
            tab.isAudible = false
            if tab.isMuted, let webView = liveWebView(for: tab.id) { TabAudio.setMuted(false, in: webView) }
            tab.isMuted = false
        }
        for tab in allTabs where tab.volume < 1 {
            tab.volume = 1
            if let webView = liveWebView(for: tab.id) { Task { await TabVolume.apply(1, in: webView) } }
        }
        showsSoundMixer = false
    }

    /// Starts watching sound in the tabs that already have a web view (the Audio feature was turned on).
    func startAudioObservers() {
        for tab in allTabs where audioObservers[tab.id] == nil {
            if let webView = liveWebView(for: tab.id) { pageToolsDidCreate(webView, for: tab) }
        }
    }

    /// Clears what a turned-off feature left on screen, and checks open pages for one that was turned on
    /// (otherwise the Reader and Translate buttons would only come back after a reload).
    func featuresDidChange(turnedOn: Set<BrowserFeature> = []) {
        if !isEnabled(.reader) {
            readerArticles.removeAll()
            for id in Array(readerSummaries.keys) { endReaderSummary(for: id) }
            for tab in allTabs where tab.isReaderAvailable { tab.isReaderAvailable = false; tab.readingMinutes = nil }
        }
        if !isEnabled(.translate) {
            for tab in allTabs where tab.pageLanguage != nil { tab.pageLanguage = nil }
        }
        if isEnabled(.media) { startAudioObservers() } else { stopAudioObservers() }
        powerToolsDidChange()
        let reader = turnedOn.contains(.reader), language = turnedOn.contains(.translate)
        if reader || language {
            for tab in allTabs where tab.url != nil { checkPage(tab, reader: reader, language: language) }
        }
    }
}
