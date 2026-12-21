import Foundation
import Observation

/// Where tabs live in the window.
public enum TabLayout: String, Codable, CaseIterable, Sendable, Identifiable {
    case sidebarLeft, sidebarRight, compactTop, compactBottom

    public var id: String { rawValue }
    public var isSidebar: Bool { self == .sidebarLeft || self == .sidebarRight }

    public var displayName: String {
        switch self {
        case .sidebarLeft: "Sidebar on the left"
        case .sidebarRight: "Sidebar on the right"
        case .compactTop: "Compact tabs on top"
        case .compactBottom: "Compact tabs at the bottom"
        }
    }
}

/// How lively animations are. Mapped to real animations in DesignSystem (`MotionPreset.animation`).
public enum MotionPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case calm, standard, snappy, off

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .calm: "Calm"
        case .standard: "Default"
        case .snappy: "Snappy"
        case .off: "Off"
        }
    }
}

/// Light, dark, or following macOS.
public enum AppAppearance: String, Codable, CaseIterable, Sendable, Identifiable {
    case system, light, dark

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}

/// What Control-Tab does.
public enum CtrlTabBehavior: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Back to the last-used tab; hold Control to cycle in recently-used order (Arc/Safari).
    case recentlyUsed
    /// Next tab in visual order (Chrome).
    case inOrder

    public var id: String { rawValue }
    public var displayName: String {
        switch self {
        case .recentlyUsed: "Recently used tabs"
        case .inOrder: "Next tab in order"
        }
    }
}

/// Built-in search engines.
public enum SearchEngine: String, Codable, CaseIterable, Sendable, Identifiable {
    case google, duckDuckGo, kagi, bing, brave, ecosia, startpage

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .google: "Google"
        case .duckDuckGo: "DuckDuckGo"
        case .kagi: "Kagi"
        case .bing: "Bing"
        case .brave: "Brave Search"
        case .ecosia: "Ecosia"
        case .startpage: "Startpage"
        }
    }

    /// `%s` is replaced by the percent-encoded query.
    var template: String {
        switch self {
        case .google: "https://www.google.com/search?q=%s"
        case .duckDuckGo: "https://duckduckgo.com/?q=%s"
        case .kagi: "https://kagi.com/search?q=%s"
        case .bing: "https://www.bing.com/search?q=%s"
        case .brave: "https://search.brave.com/search?q=%s"
        case .ecosia: "https://www.ecosia.org/search?q=%s"
        case .startpage: "https://www.startpage.com/do/search?q=%s"
        }
    }

    public func searchURL(for query: String) -> URL {
        // Encode everything that has meaning inside a query string, including "+" (which servers read as a space).
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=#?/")
        let encoded = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        return URL(string: template.replacingOccurrences(of: "%s", with: encoded))!
    }
}

#if !STOCK_WISP
/// Every user preference. Decoding tolerates missing keys so new settings never wipe old ones.
public struct BrowserSettings: Codable, Equatable, Sendable {
    public var polish = WindowPolish()
    public var layout: TabLayout = .sidebarLeft
    public var motion: MotionPreset = .standard
    /// Turns off glass, blur and shadows to save memory and GPU work.
    public var lightweightMode = false
    /// Light or dark for Wisp's own windows (pages follow it too, if they support dark mode).
    public var appearance: AppAppearance = .system
    public var searchEngine: SearchEngine = .google
    public var ctrlTabBehavior: CtrlTabBehavior = .recentlyUsed
    /// How wide the sidebar is, set by dragging its edge. Always within `sidebarWidthRange`.
    public var sidebarWidth: Double = BrowserSettings.defaultSidebarWidth
    public var restoreSessionOnLaunch = true
    /// Sends what you type in the command bar to the search engine for suggestions. Off by default (privacy).
    public var searchSuggestionsEnabled = false
    /// Background tabs idle this long give up their web view (and its memory) until you return to them.
    public var tabSleep: TabSleepTimeout = .thirtyMinutes
    /// Connect to hovered links early, and optionally pre-render the command bar's top result.
    public var prefetch: PrefetchLevel = .standard
    public var hiddenPageActions: Set<String> = []
    public var privacy = PrivacyPreferences()
    /// Wisp keeps itself under this much memory by putting the oldest background tabs to sleep. Off by default.
    public var memoryBudget: MemoryBudget = .off
    /// On battery, background tabs sleep after 5 minutes and videos wait for a click before they play.
    public var batterySaver = true
    public var performanceHistory = false
    public var automaticLightweight = true
    public var predictiveWake = false
    /// Ad and tracker blocking.
    public var shieldsLevel: ShieldsLevel = .standard
    /// Hides cookie consent banners (EasyList Cookie). Only applies while Shields are on.
    public var hideCookieBanners = true
    /// Strips tracking parameters such as `utm_source` and `fbclid` from links you open.
    public var cleanLinks = true
    /// Tells sites not to sell or share your data (Global Privacy Control).
    public var globalPrivacyControl = true
    /// Sites (hosts without "www.") where the user turned Shields off. Covers subdomains.
    public var shieldsOffSites: Set<String> = []
    /// Tries every plain-HTTP page over HTTPS first, and warns before opening one that can't do HTTPS.
    public var httpsOnly = true
    /// WebKit's warnings for known phishing and malware sites (Safe Browsing).
    public var fraudWarnings = true
    /// Sites answered Always or Never for the camera, microphone and location.
    public var sitePermissions = SitePermissions()
    /// Sites forgotten when their last tab closes (`ForgetOnClose`).
    public var forgetOnCloseSites: Set<String> = []
    /// The Touch ID lock for private windows and when locks close again (`AppLockState`).
    public var lock = LockSettings()
    /// The proxy for every Space that shares cookies, and for private windows. Spaces with their own cookies
    /// have their own (`Space.proxy`). Nil: pages go direct.
    public var proxy: ProxyServer?
    /// How strict WebKit is with each site's pages: the default and the sites set otherwise (`SiteHardening`).
    public var hardening = SiteHardening()
    /// Every Space, in sidebar order. Never empty. Kept with the settings because all windows share them
    /// and change together; each window keeps its own tabs per Space (in the session).
    public var spaces: [Space] = [.home] {
        didSet { if spaces.isEmpty || Set(spaces.map(\.id)).count != spaces.count { spaces = SpaceList.normalized(spaces) } }
    }

    /// Unpinned tabs you haven't used for this long are closed and kept in Archived Tabs.
    public var autoArchive: AutoArchiveTimeout = .oneDay
    /// Where links from other apps open when no routing rule matches.
    public var externalLinks: ExternalLinkTarget = .newTab
    /// "Links to this site open in that Space."
    public var linkRoutingRules: [LinkRoutingRule] = []
    /// Links from a pinned tab to another site open in Peek instead of replacing the pinned page.
    public var peekFromPinnedTabs = true
    /// False until the user has chosen "Start browsing" or finished setup on the welcome screen. Settings
    /// saved before onboarding existed decode as true, so existing users never see the welcome screen.
    public var hasCompletedSetup = false
    /// True after "Start browsing" skipped setup: the new-tab page offers import and default browser once.
    public var showsSetupTip = false
    /// Features the user switched off. Stored as "off" so features added later start on.
    public var disabledFeatures: Set<BrowserFeature> = []
    /// Opt-in features (`BrowserFeature.isOptIn`) the user switched on.
    public var enabledOptInFeatures: Set<BrowserFeature> = []
    /// When websites are made dark.
    public var darkPages: DarkPagesMode = .off
    /// Sites (hosts without "www.") kept as they are while dark mode is on. Covers subdomains.
    public var darkPagesOffSites: Set<String> = []
    public var readerStyle = ReaderStyle()
    /// Bangs the user added (they win over built-in ones with the same trigger).
    public var customBangs: [Bang] = []
    /// While focusing, sites in `focusSites` show a "You're focusing" page instead.
    public var focusBlocksSites = true
    /// Distracting sites (hosts without "www.") blocked while focusing. Covers subdomains.
    public var focusSites: [String] = FocusBlocklist.suggested
    /// How long a focus session lasts unless ended sooner.
    public var focusDuration: FocusDuration = .minutes25
    /// Daily time limits for sites, part of Focus ("youtube.com, 20 minutes a day").
    public var siteLimits: [SiteTimeLimit] = []
    /// The page you're on can be continued on your iPhone or iPad (Handoff). Private windows never offer it.
    public var handoff = true
    /// How the Spotify mini player looks: a small row, a turntable or an aura of the cover's colors.
    public var miniPlayerStyle: MiniPlayerStyle = .mini
    /// Keeps text copied in Wisp, in memory only, for the notes panel and the command bar. Off by default.
    public var clipboardHistory = false
    /// Web apps made from sites (each is its own app in ~/Applications).
    public var webApps: [WebApp] = []
    /// The keyboard layout picked in setup or Settings ▸ Shortcuts.
    public var shortcutPreset: ShortcutPreset = .arc
    /// Shortcuts the user changed, on top of the preset.
    public var customShortcuts: [ShortcutOverride] = []
    /// How long finished downloads stay in the downloads list (the files stay on disk).
    public var downloadsRetention: DownloadsRetention = .oneMonth
    /// Off / when I ask / automatically, for each assistant feature (under the Assistant switch).
    public var assistantModes = AssistantModes()
    /// Who answers in the assistant's chat. Apple Intelligence unless the user picks a cloud provider.
    public var chatEngine: ChatEngine = .appleIntelligence
    /// The assistant lives in the page's top corner as an orb (under the Assistant switch). Off: the side panel only.
    public var assistantOrb = true
    /// How far from the page's right edge the orb sits, set by dragging it (`OrbPlacement` keeps it on the page).
    public var assistantOrbInset: Double = OrbPlacement.margin
    /// Notes and the chat as a small, see-through card over the page.
    public var discreetCard = DiscreetCard()
    /// Study sessions' lengths and options, school hours for site limits, and Lecture mode's speeds per site.
    public var study = StudySettings()
    /// Which tools, suggestions and first-use hints the user has used or dismissed (so they never nag).
    public var discovery = DiscoveryState()
    /// Each Space's place draws the window on its own paper (lined, graph, plain). Off: the classic glass look.
    public var placeLooks = true
    /// The page fills the window: no margin around it, no rounded corners, no outline.
    public var borderless = false
    /// A sidebar layout shows a slim strip of tab icons instead of the full sidebar with titles.
    public var compactSidebar = false
    /// Small everyday helpers (link peek by long-press, auto picture in picture, typed text, highlights…).
    public var conveniences = ConvenienceSettings()
    /// Sites docked in the side apps bar, and the bar's options.
    public var sideApps = SideAppSettings()
    /// Clean up's picks (what to clear, how far back, keep favorites signed in), remembered between visits.
    public var cleanup = CleanupSettings()
    /// The panic button: what it shows while your tabs are hidden.
    public var panic = PanicSettings()
    /// Proton VPN from Wisp: when Wisp turns it on by itself, and its address pill badge.
    public var vpn = VPNSettings()
    /// Built-in mods (page styles, filters, sounds, ambience) that are on, and their volumes.
    public var mods = ModSettings()
    /// Tools pinned to the top of the Tools menu, in the order they were pinned.
    public var pinnedTools: [WispTool] = []

    public init() {}

    public func isEnabled(_ feature: BrowserFeature) -> Bool {
        feature.isOptIn ? enabledOptInFeatures.contains(feature) : !disabledFeatures.contains(feature)
    }

    public mutating func setEnabled(_ feature: BrowserFeature, _ on: Bool) {
        if feature.isOptIn {
            if on { enabledOptInFeatures.insert(feature) } else { enabledOptInFeatures.remove(feature) }
        } else {
            if on { disabledFeatures.remove(feature) } else { disabledFeatures.insert(feature) }
        }
    }

    /// Every feature that's off now, opt-in ones included.
    public var offFeatures: Set<BrowserFeature> {
        Set(BrowserFeature.allCases.filter { !isEnabled($0) })
    }

    /// How an assistant feature behaves right now: off whenever the Assistant switch is off.
    public func assistantMode(_ tool: AssistantTool) -> AssistantMode {
        isEnabled(.assistant) ? assistantModes[tool] : .off
    }

    /// The orb is in its corner: the Assistant is on, and so is its orb.
    public var showsAssistantOrb: Bool { isEnabled(.assistant) && assistantOrb }

    /// Every menu shortcut in effect: the preset with the user's changes.
    public var shortcuts: ShortcutMap { ShortcutMap(preset: shortcutPreset, overrides: customShortcuts) }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func value<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let d = BrowserSettings()
        polish = value(.polish, d.polish)
        layout = value(.layout, d.layout)
        motion = value(.motion, d.motion)
        lightweightMode = value(.lightweightMode, d.lightweightMode)
        searchEngine = value(.searchEngine, d.searchEngine)
        ctrlTabBehavior = value(.ctrlTabBehavior, d.ctrlTabBehavior)
        sidebarWidth = Self.clampedSidebarWidth(value(.sidebarWidth, d.sidebarWidth))
        restoreSessionOnLaunch = value(.restoreSessionOnLaunch, d.restoreSessionOnLaunch)
        searchSuggestionsEnabled = value(.searchSuggestionsEnabled, d.searchSuggestionsEnabled)
        tabSleep = value(.tabSleep, d.tabSleep)
        prefetch = value(.prefetch, d.prefetch)
        memoryBudget = value(.memoryBudget, d.memoryBudget)
        batterySaver = value(.batterySaver, d.batterySaver)
        performanceHistory = value(.performanceHistory, d.performanceHistory)
        automaticLightweight = value(.automaticLightweight, d.automaticLightweight)
        predictiveWake = value(.predictiveWake, d.predictiveWake)
        hiddenPageActions = value(.hiddenPageActions, d.hiddenPageActions)
        privacy = value(.privacy, d.privacy)
        shieldsLevel = value(.shieldsLevel, d.shieldsLevel)
        hideCookieBanners = value(.hideCookieBanners, d.hideCookieBanners)
        cleanLinks = value(.cleanLinks, d.cleanLinks)
        globalPrivacyControl = value(.globalPrivacyControl, d.globalPrivacyControl)
        shieldsOffSites = value(.shieldsOffSites, d.shieldsOffSites)
        httpsOnly = value(.httpsOnly, d.httpsOnly)
        fraudWarnings = value(.fraudWarnings, d.fraudWarnings)
        sitePermissions = value(.sitePermissions, d.sitePermissions)
        forgetOnCloseSites = value(.forgetOnCloseSites, d.forgetOnCloseSites)
        lock = value(.lock, d.lock)
        proxy = value(.proxy, d.proxy)
        hardening = value(.hardening, d.hardening)
        spaces = SpaceList.normalized(value(.spaces, d.spaces))
        autoArchive = value(.autoArchive, d.autoArchive)
        externalLinks = value(.externalLinks, d.externalLinks)
        linkRoutingRules = value(.linkRoutingRules, d.linkRoutingRules)
        peekFromPinnedTabs = value(.peekFromPinnedTabs, d.peekFromPinnedTabs)
        appearance = value(.appearance, d.appearance)
        hasCompletedSetup = value(.hasCompletedSetup, true) // saved before onboarding existed: already set up
        showsSetupTip = value(.showsSetupTip, d.showsSetupTip)
        // Names a newer or older build doesn't know are skipped instead of failing the whole set.
        disabledFeatures = Set(value(.disabledFeatures, [String]()).compactMap(BrowserFeature.init(rawValue:)))
        enabledOptInFeatures = Set(value(.enabledOptInFeatures, [String]()).compactMap(BrowserFeature.init(rawValue:)))
        darkPages = value(.darkPages, d.darkPages)
        darkPagesOffSites = value(.darkPagesOffSites, d.darkPagesOffSites)
        readerStyle = value(.readerStyle, d.readerStyle)
        customBangs = value(.customBangs, d.customBangs)
        focusBlocksSites = value(.focusBlocksSites, d.focusBlocksSites)
        focusSites = value(.focusSites, d.focusSites)
        focusDuration = value(.focusDuration, d.focusDuration)
        siteLimits = value(.siteLimits, d.siteLimits)
        handoff = value(.handoff, d.handoff)
        miniPlayerStyle = value(.miniPlayerStyle, d.miniPlayerStyle)
        clipboardHistory = value(.clipboardHistory, d.clipboardHistory)
        webApps = value(.webApps, d.webApps)
        shortcutPreset = value(.shortcutPreset, d.shortcutPreset)
        // One shortcut a newer build added is dropped, not the whole list.
        customShortcuts = value(.customShortcuts, [LossyShortcutOverride]()).compactMap(\.value)
        downloadsRetention = value(.downloadsRetention, d.downloadsRetention)
        assistantModes = value(.assistantModes, d.assistantModes)
        chatEngine = value(.chatEngine, d.chatEngine)
        assistantOrb = value(.assistantOrb, d.assistantOrb)
        assistantOrbInset = value(.assistantOrbInset, d.assistantOrbInset)
        discreetCard = value(.discreetCard, d.discreetCard)
        study = value(.study, d.study)
        discovery = value(.discovery, d.discovery)
        placeLooks = value(.placeLooks, d.placeLooks)
        borderless = value(.borderless, d.borderless)
        compactSidebar = value(.compactSidebar, d.compactSidebar)
        conveniences = value(.conveniences, d.conveniences)
        sideApps = value(.sideApps, d.sideApps)
        cleanup = value(.cleanup, d.cleanup)
        panic = value(.panic, d.panic)
        vpn = value(.vpn, d.vpn)
        mods = value(.mods, d.mods)
        // A tool a newer build added is dropped, not the whole list.
        pinnedTools = value(.pinnedTools, [String]()).compactMap(WispTool.init(rawValue:))
    }
}

/// App-wide settings, persisted as JSON in UserDefaults.
@MainActor
@Observable
public final class SettingsStore {
    public private(set) var settings: BrowserSettings
    /// The shortcuts in effect, kept ready: views ask for hints on every redraw, and building the map each
    /// time added up. Changes only when the preset or the user's own shortcuts do.
    public private(set) var shortcuts: ShortcutMap
    @ObservationIgnored private let defaults: UserDefaults
    private static let key = "wisp.settings.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loaded: BrowserSettings
        if let data = defaults.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(BrowserSettings.self, from: data) {
            loaded = decoded
        } else {
            loaded = BrowserSettings()
        }
        settings = loaded
        shortcuts = loaded.shortcuts
    }

    public func update(_ change: (inout BrowserSettings) -> Void) {
        var copy = settings
        change(&copy)
        guard copy != settings else { return }
        let shortcutsChanged = copy.shortcutPreset != settings.shortcutPreset || copy.customShortcuts != settings.customShortcuts
        settings = copy
        if shortcutsChanged { shortcuts = copy.shortcuts }
        if let data = try? JSONEncoder().encode(copy) {
            defaults.set(data, forKey: Self.key)
        }
    }
}
#endif
