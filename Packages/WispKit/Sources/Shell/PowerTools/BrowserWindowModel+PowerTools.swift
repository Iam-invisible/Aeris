import AppKit
import Boosts
import BrowserCore
import DesignSystem
import Notes
import WebApps
import WebEngine
import WebKit

/// The power tools in a window: the notes and boost panels beside the page, zapping, focus mode and
/// "Make Web App". Each checks its switch in Settings ▸ Tools first.
extension BrowserWindowModel {
    // MARK: Side panel

    func toggleSidePanel(_ panel: SidePanel) {
        // Private windows keep nothing: no notes, no boosts (the assistant keeps nothing, so it's allowed).
        guard isEnabled(panel.feature), !isPrivate || panel == .assistant else { return }
        withMotion(motion) { sidePanel = sidePanel == panel ? nil : panel }
        if sidePanel != .boost { stopZapping() }
    }

    func closeSidePanel() {
        stopZapping()
        withMotion(motion) { sidePanel = nil }
    }

    /// Closes what belongs to a feature that was just turned off.
    func powerToolsDidChange() {
        if sidePanel == .notes, !isEnabled(.notes) { closeSidePanel() }
        if sidePanel == .boost, !isEnabled(.boosts) { closeSidePanel() }
        if sidePanel == .assistant, !isEnabled(.assistant) { closeSidePanel() }
        if !settings.settings.showsAssistantOrb, orb.state != OrbState() { orb.reset() }
        if let panel = sidePanel, panel == .study || panel == .lecture, !isEnabled(panel.feature) { closeSidePanel() }
        if !canExplain { closeExplanation() }
        if !isEnabled(.webApps) { webAppDraft = nil }
        if !isEnabled(.sideApps) { closeSideApps() }
    }

    // MARK: Notes

    /// The selected page's site, as notes are keyed.
    var noteSite: String? { selectedTab?.url.flatMap(NoteSite.key(for:)) }

    /// Quotes the page's selected text into the site's note and opens the notes panel.
    func addSelectionToNote() {
        guard isEnabled(.notes), !isPrivate, let tools = powerTools, let tab = selectedTab, let url = tab.url,
              let webView = liveWebView(for: tab.id) else { return }
        Task {
            let selection = (try? await webView.evaluateJavaScript("window.getSelection().toString()")) as? String ?? ""
            guard !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                showPageToolNote("Select some text on the page first.")
                return
            }
            tools.notes.append(NoteSite.quote(selection, title: tab.title, url: url), toSite: NoteSite.key(for: url))
            if sidePanel != .notes { withMotion(motion) { sidePanel = .notes } }
        }
    }

    // MARK: Boosts

    /// The selected page's site, as boosts are keyed.
    var boostSite: String? { selectedTab?.url.flatMap(BoostMatching.siteKey(for:)) }

    /// The boost that applies to the selected page, or a new empty one for its site.
    var selectedBoost: Boost? {
        guard let tools = powerTools, let url = selectedTab?.url, let site = boostSite else { return nil }
        return tools.boosts.boost(for: url) ?? Boost(site: site)
    }

    func updateSelectedBoost(_ change: (inout Boost) -> Void) {
        guard isEnabled(.boosts), let tools = powerTools, var boost = selectedBoost else { return }
        change(&boost)
        tools.boosts.save(boost)
    }

    func deleteSelectedBoost() {
        guard let tools = powerTools, let boost = selectedBoost else { return }
        stopZapping()
        tools.boosts.delete(boost.id)
    }

    /// Restyles open pages after a boost changed (the page script only covers the next load).
    func refreshBoostedPages(_ store: BoostStore) {
        for tab in allTabs {
            guard let url = tab.url, let webView = liveWebView(for: tab.id) else { continue }
            let boost = store.boost(for: url)
            let css = boost.map { $0.isEnabled ? BoostCSS.stylesheet(for: $0) : "" } ?? ""
            Task { await BoostScript.update(webView, css: css) }
        }
    }

    var isZapping: Bool { zappingTabID != nil && zappingTabID == selectedTab?.id }

    /// Click parts of the page to hide them, until Escape or Done.
    func startZapping() {
        guard isEnabled(.boosts), let tab = selectedTab, let webView = liveWebView(for: tab.id) else { return }
        zappingTabID = tab.id
        let id = tab.id
        Task {
            while zappingTabID == id, let selector = await ZapScript.nextPick(in: webView) {
                guard zappingTabID == id else { break }
                updateSelectedBoost { boost in
                    if !boost.hiddenSelectors.contains(selector) { boost.hiddenSelectors.append(selector) }
                }
            }
            if zappingTabID == id { zappingTabID = nil }
        }
    }

    func stopZapping() {
        guard let id = zappingTabID else { return }
        zappingTabID = nil
        if let webView = liveWebView(for: id) { Task { await ZapScript.stop(in: webView) } }
    }

    func unhide(_ selector: String) {
        updateSelectedBoost { $0.hiddenSelectors.removeAll { $0 == selector } }
        if let tab = selectedTab, let webView = liveWebView(for: tab.id) {
            Task { await ZapScript.unhide(selector, in: webView) }
        }
    }

    // MARK: Focus

    var isFocusing: Bool { powerTools?.isFocusing ?? false }

    func toggleFocus() {
        guard isEnabled(.focus), let tools = powerTools else { return }
        withMotion(motion) {
            if tools.isFocusing { tools.endFocus() } else { tools.startFocus() }
        }
    }

    // MARK: Web apps

    /// Opens the "Make Web App" sheet for the selected page and starts fetching its icon.
    func makeWebApp() {
        guard isEnabled(.webApps), !isPrivate, let tab = selectedTab, let url = tab.url,
              ["http", "https"].contains(url.scheme?.lowercased()), let host = url.host() else { return }
        let draft = WebAppDraft(name: WebAppNaming.suggestedName(title: tab.title, host: host), url: url)
        webAppDraft = draft
        guard let webView = liveWebView(for: tab.id) else { return }
        let tint = NSColor(theme.accent)
        Task {
            let icon = await WebAppIcon.make(for: webView, name: draft.name, tint: tint)
            if webAppDraft?.id == draft.id { webAppDraft?.icon = icon }
        }
    }

    func createWebApp() {
        guard var draft = webAppDraft else { return }
        let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        draft.isCreating = true
        webAppDraft = draft
        let app = WebApp(name: name, startURL: draft.url)
        // A letter icon follows a changed name.
        let icon = draft.icon ?? WebAppIcon.render(image: nil, letter: String(name.prefix(1)).uppercased(),
                                                   tint: NSColor(theme.accent))
        Task {
            do {
                _ = try await WebAppInstaller.install(app, icon: icon)
                settings.update { $0.webApps.append(app) }
                webAppDraft = nil
                // Give Launch Services a moment to see the new app before opening it.
                try? await Task.sleep(for: .milliseconds(300))
                WebAppInstaller.open(app)
            } catch {
                webAppDraft?.isCreating = false
                webAppDraft?.problem = switch error as? WebAppInstaller.Failure {
                case .missingTemplate: "This copy of \(Brand.name) can't make web apps."
                case .couldNotSign: "macOS wouldn't sign the new app."
                default: "Couldn't write the app to ~/Applications."
                }
            }
        }
    }
}

/// The "Make Web App" sheet's state.
struct WebAppDraft: Identifiable {
    let id = UUID()
    var name: String
    let url: URL
    var icon: CGImage?
    var isCreating = false
    var problem: String?
}
