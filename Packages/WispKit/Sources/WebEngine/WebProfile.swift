import AppKit
import BrowserCore
import WebKit

/// A browsing identity: one website data store (cookies, storage, cache) plus the shared settings every
/// web view in it uses. There's the standard profile, one per private window, and one per Space that keeps
/// its own data (`isolated(spaceID:)`). Every profile's web views share one extension controller
/// (`extensionController`), so each extension runs once for the whole app.
@MainActor
public final class WebProfile {
    public let id: String
    public let isPrivate: Bool
    public let dataStore: WKWebsiteDataStore
    /// Our own user scripts by name. WebKit can only remove *all* user scripts, so changing one rebuilds the set.
    private var scripts: [String: WKUserScript] = [:]
    /// Scripts that are part of Shields (cosmetic hiding, cookie pop-ups): only in web views with Shields on.
    private var shieldsScripts: [String: WKUserScript] = [:]
    /// Shields' compiled lists. They're memory-mapped files, so adding them to many web views costs nothing.
    public private(set) var contentRuleLists: [WKContentRuleList] = []
    /// Generic hiding rules, served to pages by `ShieldsCosmeticScript`.
    public private(set) var genericHiding = GenericHidingIndex()
    /// Site-specific scriptlets, injected per page load (`ShieldsScriptlets`).
    public private(set) var scriptlets = ScriptletIndex()
    /// The scriptlet source each content controller has installed right now (it depends on the site).
    private let scriptletSources = NSMapTable<WKUserContentController, NSString>(keyOptions: .weakMemory,
                                                                                 valueOptions: .strongMemory)
    private lazy var cosmeticHandler = CosmeticHidingHandler(profile: self)
    /// Sites where the user turned Shields off (see `ShieldsSite`).
    public var shieldsOffSites: Set<String> = []
    /// How strict WebKit is with each site (`SiteHardening`). Applies from each tab's next page load.
    public var hardening = SiteHardening()
    /// Strip tracking parameters from links before opening them (`LinkCleaner`).
    public var cleansLinks = true
    /// Tell sites not to sell or share your data (`GlobalPrivacyControl`). Applies from each tab's next page load.
    public var sendsPrivacySignal = true {
        didSet {
            guard sendsPrivacySignal != oldValue, !GlobalPrivacyControl.isBuiltIn else { return }
            for controller in controllers.allObjects { reinstallScripts(in: controller) }
        }
    }
    /// Told about every request Shields blocked (for the lifetime stats). Left nil for private windows.
    public var onBlockedRequest: ((URL) -> Void)?
    /// Try plain-HTTP pages over HTTPS first (`HTTPSOnlyState`).
    public var httpsOnly = true
    /// Hosts the user chose to open over plain HTTP. Kept for this run of the app only, like Safari.
    public var httpAllowedHosts: Set<String> = []
    /// The proxy this profile's pages go through, or nil for direct (`setProxy(_:password:)`).
    public internal(set) var proxy: ProxyServer?
    /// What `setProxy` last gave WebKit (the server and whether a password came with it), so re-applying the
    /// same settings doesn't reset the network process's connections.
    var appliedProxy: ProxyServer?
    var appliedProxyHasPassword = false
    /// For Wisp's own fetches on this profile's behalf (site icons, search suggestions), so they go through the
    /// proxy too. Nil without a proxy: callers use their usual session.
    public internal(set) var proxiedSession: URLSession?
    /// One preferences object for every web view in the profile, so changing it reaches open tabs too.
    private let preferences: WKPreferences = {
        let preferences = WKPreferences()
        preferences.isFraudulentWebsiteWarningEnabled = true
        preferences.isElementFullscreenEnabled = true
        preferences.isTextInteractionEnabled = true
        WebProfile.enableDeveloperExtras(preferences)
        WebProfile.enablePictureInPicture(preferences)
        return preferences
    }()
    /// Made the first time something preconnects (the command bar, a sleeping tab you point at).
    private lazy var preconnector = ServerPreconnector { [unowned self] in
        let config = WKWebViewConfiguration()
        config.websiteDataStore = dataStore
        config.applicationNameForUserAgent = UserAgent.applicationName
        return config
    }

    /// Opens a connection to `url`'s server in this profile's network pool, so a page load there skips DNS, TCP
    /// and TLS. Only the server is contacted. The caller decides whether prefetching is allowed.
    public func preconnect(to url: URL) {
        guard let origin = PrefetchPolicy.origin(of: url) else { return }
        preconnector.preconnect(to: origin)
    }

    /// WebKit's warnings for known phishing and malware sites.
    public var fraudWarnings: Bool {
        get { preferences.isFraudulentWebsiteWarningEnabled }
        set { if newValue != fraudWarnings { preferences.isFraudulentWebsiteWarningEnabled = newValue } }
    }
    /// Each web view gets its own content controller (sharing the scripts and lists), so Shields can be off
    /// for one site without affecting other tabs. Popups share their opener's controller, as WebKit requires.
    private let controllers = NSHashTable<WKUserContentController>.weakObjects()
    /// The controllers that currently have the rule lists installed.
    private let shieldedControllers = NSHashTable<WKUserContentController>.weakObjects()

    /// The app's extension controller, once an extension is on. Web views made after it's set get the
    /// extensions' content scripts; existing ones get them when they're next created (reload or wake).
    public static var extensionController: WKWebExtensionController?

    public static let standard = WebProfile(id: "default", isPrivate: false, dataStore: .default())

    public private(set) var isDisposable = false

    /// Each private window gets its own in-memory store that disappears when the window closes.
    public static func makePrivate(disposable: Bool = false) -> WebProfile {
        let profile = WebProfile(id: "private-\(UUID().uuidString)", isPrivate: true, dataStore: .nonPersistent())
        profile.isDisposable = disposable
        return profile
    }

    /// A Space with its own cookies and site data. WebKit keeps the store on disk under the Space's id, so
    /// it survives relaunches. One profile per Space is shared by every window (the caller caches it).
    public static func isolated(spaceID: UUID) -> WebProfile {
        WebProfile(id: "space-\(spaceID.uuidString)", isPrivate: false, dataStore: WKWebsiteDataStore(forIdentifier: spaceID))
    }

    /// Deletes a Space's own data store from disk. Every web view using it must be gone first, or WebKit
    /// refuses; the caller closes them before asking.
    public static func removeIsolatedData(spaceID: UUID) async throws {
        try await WKWebsiteDataStore.remove(forIdentifier: spaceID)
    }

    /// Deletes the data stores of Spaces that no longer exist (a delete that failed because a page was
    /// still closing, or a crash in between). Runs once at launch, before any Space's store is opened.
    public static func removeOrphanedIsolatedData(keeping spaceIDs: Set<UUID>) async {
        for id in await WKWebsiteDataStore.allDataStoreIdentifiers where !spaceIDs.contains(id) {
            try? await WKWebsiteDataStore.remove(forIdentifier: id)
        }
    }

    init(id: String, isPrivate: Bool, dataStore: WKWebsiteDataStore) {
        self.id = id
        self.isPrivate = isPrivate
        self.dataStore = dataStore
        Self.allProfiles.add(self)
    }

    // MARK: Feature scripts (every profile)

    /// Every profile alive, so a feature's script reaches all web views at once.
    private static let allProfiles = NSHashTable<WebProfile>.weakObjects()
    /// Scripts features add to every web view in every profile (dark mode), by name.
    private static var featureScripts: [String: WKUserScript] = [:]

    /// Installs (or with nil, removes) a feature's user script in every profile. Takes effect on each tab's
    /// next page load; features that need it sooner run their script on open pages themselves.
    public static func setFeatureScript(_ script: WKUserScript?, named name: String) {
        if script == nil, featureScripts[name] == nil { return }
        featureScripts[name] = script
        for profile in allProfiles.allObjects {
            for controller in profile.controllers.allObjects { profile.reinstallScripts(in: controller) }
        }
    }

    /// Message handlers features add to every web view in every profile (passwords), by name.
    private static var featureHandlers: [String: (handler: any WKScriptMessageHandlerWithReply, world: WKContentWorld)] = [:]

    /// Adds (or with nil, removes) a feature's script message handler in every web view of every profile,
    /// open ones included. The feature's script calls it as `window.webkit.messageHandlers.<name>` in `world`.
    public static func setFeatureMessageHandler(_ handler: (any WKScriptMessageHandlerWithReply)?, named name: String,
                                                in world: WKContentWorld) {
        if handler == nil, featureHandlers[name] == nil { return }
        let controllers = allProfiles.allObjects.flatMap { $0.controllers.allObjects }
        if let old = featureHandlers[name] {
            for controller in controllers { controller.removeScriptMessageHandler(forName: name, contentWorld: old.world) }
        }
        featureHandlers[name] = handler.map { ($0, world) }
        if let handler {
            for controller in controllers { controller.addScriptMessageHandler(handler, contentWorld: world, name: name) }
        }
    }

    /// Installs (or with nil, removes) a named user script. Takes effect on the next page load in each tab.
    /// - Parameter requiresShields: only run it on sites where Shields are on.
    public func setUserScript(_ script: WKUserScript?, named name: String, requiresShields: Bool = false) {
        if script == nil, scripts[name] == nil, shieldsScripts[name] == nil { return }
        scripts[name] = requiresShields ? nil : script
        shieldsScripts[name] = requiresShields ? script : nil
        for controller in controllers.allObjects { reinstallScripts(in: controller) }
    }

    private func reinstallScripts(in controller: WKUserContentController) {
        controller.removeAllUserScripts()
        installScripts(in: controller)
    }

    public func hasUserScript(named name: String) -> Bool { scripts[name] != nil || shieldsScripts[name] != nil }

    private func installScripts(in controller: WKUserContentController) {
        if sendsPrivacySignal, !GlobalPrivacyControl.isBuiltIn { controller.addUserScript(GlobalPrivacyControl.userScript()) }
        for key in scripts.keys.sorted() { controller.addUserScript(scripts[key]!) }
        for key in Self.featureScripts.keys.sorted() { controller.addUserScript(Self.featureScripts[key]!) }
        if shieldedControllers.contains(controller) {
            for key in shieldsScripts.keys.sorted() { controller.addUserScript(shieldsScripts[key]!) }
        }
        if let source = scriptletSources.object(forKey: controller) {
            controller.addUserScript(ShieldsScriptlets.userScript(source as String))
        }
    }

    /// Which `setShieldsRules` call the profile last got, so callers can skip re-applying the same rules.
    public private(set) var shieldsRulesVersion = 0

    /// Replaces Shields' rules in every web view that has Shields on. Applies from the next request.
    public func setShieldsRules(_ lists: [WKContentRuleList], genericHiding: GenericHidingIndex,
                                scriptlets: ScriptletIndex = ScriptletIndex(), version: Int) {
        shieldsRulesVersion = version
        self.genericHiding = genericHiding
        self.scriptlets = scriptlets
        contentRuleLists = lists
        for controller in shieldedControllers.allObjects {
            controller.removeAllContentRuleLists()
            for list in lists { controller.add(list) }
        }
    }

    func hasShields(_ controller: WKUserContentController) -> Bool { shieldedControllers.contains(controller) }

    /// Turns Shields on or off in `webView` for a page at `url`, following the user's per-site choice.
    /// Called before each main-frame navigation; the page's requests then use the new setting.
    @discardableResult
    public func applyShields(for url: URL?, to webView: WKWebView) -> Bool {
        let controller = webView.configuration.userContentController
        let wanted = !ShieldsSite.matches(url, anyOf: shieldsOffSites)
        let installed = shieldedControllers.contains(controller)
        if wanted, !installed {
            for list in contentRuleLists { controller.add(list) }
            shieldedControllers.add(controller)
        } else if !wanted, installed {
            controller.removeAllContentRuleLists()
            shieldedControllers.remove(controller)
        }
        var needsScripts = wanted != installed && !shieldsScripts.isEmpty
        // Scriptlets are per site, so the script changes when the tab moves to a site with different ones.
        // It's sent to the page's process before the navigation goes ahead, so it runs at the new page's start.
        let source = wanted ? ShieldsScriptlets.source(for: scriptlets.calls(for: url)) : nil
        if source != scriptletSources.object(forKey: controller) as String? {
            if let source {
                scriptletSources.setObject(source as NSString, forKey: controller)
            } else {
                scriptletSources.removeObject(forKey: controller)
            }
            needsScripts = true
        }
        if needsScripts { reinstallScripts(in: controller) }
        return wanted
    }

    public func makeConfiguration() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controllers.add(controller)
        shieldedControllers.add(controller)
        installScripts(in: controller)
        controller.addScriptMessageHandler(cosmeticHandler, contentWorld: ShieldsCosmeticScript.world,
                                           name: ShieldsCosmeticScript.handlerName)
        for (name, entry) in Self.featureHandlers {
            controller.addScriptMessageHandler(entry.handler, contentWorld: entry.world, name: name)
        }
        for list in contentRuleLists { controller.add(list) }
        config.websiteDataStore = dataStore
        config.userContentController = controller
        config.applicationNameForUserAgent = UserAgent.applicationName
        config.upgradeKnownHostsToHTTPS = true
        config.allowsAirPlayForMediaPlayback = true
        // Battery saver: nothing plays until you click (WebKit's default lets pages autoplay).
        if AutoplayHold.isOn { config.mediaTypesRequiringUserActionForPlayback = .all }
        config.preferences = preferences
        // The default for web views without a tab (page watch); tabs set it again for each page load.
        GlobalPrivacyControl.apply(sendsPrivacySignal, to: config.defaultWebpagePreferences)
        // Private windows get it too: WebKit only lets extensions in there when they're allowed.
        if !isDisposable, let extensionController = Self.extensionController { config.webExtensionController = extensionController }
        return config
    }

    /// - Parameter configuration: pass WebKit's configuration for popups (`createWebViewWith`), which
    ///   must be used as-is so `window.opener` keeps working (needed for OAuth sign-in windows).
    public func makeWebView(configuration: WKWebViewConfiguration? = nil) -> WKWebView {
        let webView = WispWebView(frame: .zero, configuration: configuration ?? makeConfiguration())
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.isInspectable = true
        return webView
    }

    /// Adds "Inspect Element" to the context menu, like Safari's Develop menu.
    /// This is a long-standing WebKit preference without public API; it's guarded so a future macOS that
    /// removes it simply skips it (see DECISIONS.md).
    private static func enableDeveloperExtras(_ preferences: WKPreferences) {
        let setter = NSSelectorFromString("_setDeveloperExtrasEnabled:")
        guard preferences.responds(to: setter) else { return }
        preferences.setValue(true, forKey: "developerExtrasEnabled")
    }

    /// Lets videos play in picture in picture (View ▸ Picture in Picture, and sites' own PiP buttons).
    /// macOS web views don't allow it by default and the switch has no public API there (it's public on
    /// iOS); Safari turns it on. Guarded like developer extras: without it, PiP just stays unavailable.
    private static func enablePictureInPicture(_ preferences: WKPreferences) {
        let setter = NSSelectorFromString("_setAllowsPictureInPictureMediaPlayback:")
        guard preferences.responds(to: setter) else { return }
        preferences.setValue(true, forKey: "allowsPictureInPictureMediaPlayback")
    }
}

/// Safari-compatible user agent suffix. Without the "Safari" token, many sites serve degraded pages to
/// unfamiliar WebKit browsers. We mirror the installed Safari version so sites see a current browser.
/// Extensions' own pages use it too: some (Bitwarden) look for "Safari" or "Chrome" to know where they run.
public enum UserAgent {
    public static let applicationName: String = {
        let plist = URL(fileURLWithPath: "/Applications/Safari.app/Contents/Info.plist")
        var version = "26.0"
        if let info = NSDictionary(contentsOf: plist), let v = info["CFBundleShortVersionString"] as? String {
            version = v
        }
        return "Version/\(version) Safari/605.1.15"
    }()
}
