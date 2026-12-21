import AppKit
import BrowserCore
import Coursework
import Foundation
import LiveText
import Observation
import PageMemory
import WebEngine
import WebKit

/// The everyday helpers shared by every window: their page scripts (installed only while each switch is on) and
/// their small stores, each made the first time it's needed. Windows ask it for drafts, reading positions,
/// due dates and currency rates; it routes page messages to the window that owns the page.
///
/// Why one app-wide object: the scripts and stores are app-wide (every window's pages share them), and keeping them
/// here keeps `AppController` and `BrowserWindowModel` to a line or two each.
@MainActor
@Observable
final class Conveniences {
    static let shared = Conveniences()

    @ObservationIgnored private(set) var settings = ConvenienceSettings()
    /// Every open browser window's model, newest last (set by the app).
    @ObservationIgnored var windows: () -> [BrowserWindowModel] = { [] }

    @ObservationIgnored private var installedLinkPress = false
    @ObservationIgnored private var installedMemory: Set<String> = []
    @ObservationIgnored private var menusInstalled = false

    // MARK: Stores (lazy)

    @ObservationIgnored private var loadedVault: TypedTextVault?
    var vault: TypedTextVault {
        if let loadedVault { return loadedVault }
        let vault = TypedTextVault(fileURL: Brand.applicationSupportURL.appendingPathComponent("typed-text.sealed"))
        loadedVault = vault
        return vault
    }

    @ObservationIgnored private var loadedPositions: PrivateJSONStore<ReadingPositions>?
    var positions: PrivateJSONStore<ReadingPositions> {
        if let loadedPositions { return loadedPositions }
        let store = PrivateJSONStore<ReadingPositions>(fileName: "reading-positions.json", empty: ReadingPositions())
        store.change { $0.prune(now: .now) }
        loadedPositions = store
        return store
    }

    /// Due dates you added (for the sidebar countdown). Loaded at launch only when the file exists.
    private(set) var dueDates: DueDateList?
    @ObservationIgnored private var dueDateStore: PrivateJSONStore<DueDateList>?
    @ObservationIgnored private var loadedAdder: DueDateAdder?
    var adder: DueDateAdder {
        if let loadedAdder { return loadedAdder }
        let adder = DueDateAdder()
        loadedAdder = adder
        return adder
    }

    /// Currency rates, read from the cache file on the first currency question.
    @ObservationIgnored private(set) var rates: CurrencyRates?
    @ObservationIgnored private var ratesLoaded = false
    @ObservationIgnored private var ratesTask: Task<Void, Never>?

    // MARK: Applying settings

    /// Installs or removes the page scripts to match the switches. Called at launch and whenever settings change.
    func apply(_ settings: ConvenienceSettings, notesOn: Bool) {
        let previous = self.settings
        self.settings = settings
        if settings.peekOnLongPress != installedLinkPress {
            installedLinkPress = settings.peekOnLongPress
            if settings.peekOnLongPress {
                WebProfile.setFeatureScript(LinkPressScript.userScript(), named: LinkPressScript.scriptName)
                WebProfile.setFeatureMessageHandler(LinkPressScript { [weak self] webView, url in
                    self?.linkPressed(url, in: webView)
                }, named: LinkPressScript.handlerName, in: LinkPressScript.world)
            } else {
                WebProfile.setFeatureScript(nil, named: LinkPressScript.scriptName)
                WebProfile.setFeatureMessageHandler(nil, named: LinkPressScript.handlerName, in: LinkPressScript.world)
            }
        }
        var wanted: Set<String> = []
        if settings.keepTypedText { wanted.insert(PageMemoryScripts.typedTextName) }
        if settings.readingPositions { wanted.insert(PageMemoryScripts.readingName) }
        if settings.highlights, notesOn { wanted.insert(PageMemoryScripts.highlightsName) }
        if wanted != installedMemory {
            for name in installedMemory.subtracting(wanted) { WebProfile.setFeatureScript(nil, named: name) }
            for name in wanted.subtracting(installedMemory) {
                let script = switch name {
                case PageMemoryScripts.typedTextName: PageMemoryScripts.typedTextScript()
                case PageMemoryScripts.readingName: PageMemoryScripts.readingScript()
                default: PageMemoryScripts.highlightsScript()
                }
                WebProfile.setFeatureScript(script, named: name)
            }
            if installedMemory.isEmpty != wanted.isEmpty {
                WebProfile.setFeatureMessageHandler(wanted.isEmpty ? nil : PageMemoryScripts { [weak self] webView, url, message in
                    self?.received(message, from: webView, url: url)
                }, named: PageMemoryScripts.handlerName, in: PageMemoryScripts.world)
            }
            installedMemory = wanted
        }
        // Turning a helper off forgets what it kept.
        if previous.keepTypedText, !settings.keepTypedText { loadedVault?.removeAll() }
        if previous.readingPositions, !settings.readingPositions { loadedPositions?.change { $0.removeAll() } }
        if !settings.liveText { LiveTextOverlay.shared.reset() }
        if settings.dueDates, dueDates == nil,
           FileManager.default.fileExists(atPath: Brand.applicationSupportURL.appendingPathComponent("due-dates.json").path) {
            loadDueDates()
        }
        if !settings.dueDates { dueDates = nil }
        KnownIdeas.shared.apply(settings.knownIdeas)
        Rewind.shared.apply(settings.rewind, keep: settings.rewindKeep)
        installMenus()
    }

    func flush() {
        loadedVault?.flush()
        loadedPositions?.flush()
        dueDateStore?.flush()
        KnownIdeas.shared.flush()
    }

    // MARK: Routing page messages

    func model(for webView: WKWebView) -> BrowserWindowModel? {
        if let controller = webView.window?.windowController as? BrowserWindowController { return controller.model }
        return windows().first { $0.ownsWebView(webView) }
    }

    private func linkPressed(_ url: URL, in webView: WKWebView) {
        guard settings.peekOnLongPress else { return }
        model(for: webView)?.peekFromLongPress(url, in: webView)
    }

    private func received(_ message: PageMemoryMessage, from webView: WKWebView, url: URL) {
        guard let model = model(for: webView) else { return }
        model.pageMemoryMessage(message, from: webView, url: url)
    }

    // MARK: Due dates

    private func loadDueDates() {
        let store = dueDateStore ?? PrivateJSONStore<DueDateList>(fileName: "due-dates.json", empty: DueDateList())
        dueDateStore = store
        store.change { $0.prune(now: .now) }
        dueDates = store.value
    }

    func rememberDueDates(_ items: [DueDateItem]) {
        if dueDateStore == nil { loadDueDates() }
        dueDateStore?.change { list in for item in items { list.add(item) } }
        dueDates = dueDateStore?.value
    }

    func forgetDueDate(_ id: String) {
        dueDateStore?.change { $0.remove(id) }
        dueDates = dueDateStore?.value
    }

    // MARK: Currency rates

    /// The cached rates (read from disk once). Starts a fetch in the background when they're missing or a day old;
    /// `onUpdate` runs when new ones arrive.
    func currencyRates(onUpdate: @escaping @MainActor () -> Void) -> CurrencyRates? {
        if !ratesLoaded {
            ratesLoaded = true
            rates = Self.readCachedRates()
        }
        if ratesTask == nil, rates?.isStale(now: .now) ?? true {
            ratesTask = Task { [weak self] in
                let fresh = await Self.fetchRates()
                guard let self else { return }
                if let fresh {
                    self.rates = fresh
                    Self.writeCachedRates(fresh)
                    onUpdate()
                    self.ratesTask = nil
                } else {
                    // Offline: keep the cached rates and try again in a while, not on every keystroke.
                    try? await Task.sleep(for: .seconds(300))
                    self.ratesTask = nil
                }
            }
        }
        return rates
    }

    private static var ratesURL: URL { Brand.applicationSupportURL.appendingPathComponent("currency-rates.json") }

    private static func readCachedRates() -> CurrencyRates? {
        guard let data = try? Data(contentsOf: ratesURL) else { return nil }
        return try? JSONDecoder().decode(CurrencyRates.self, from: data)
    }

    private static func writeCachedRates(_ rates: CurrencyRates) {
        guard let data = try? JSONEncoder().encode(rates) else { return }
        try? data.write(to: ratesURL, options: .atomic)
    }

    private static func fetchRates() async -> CurrencyRates? {
        var request = URLRequest(url: CurrencyRates.sourceURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue(Brand.name, forHTTPHeaderField: "User-Agent")
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return CurrencyRates.parseECB(data, fetched: .now)
    }

    // MARK: Context menu

    private func installMenus() {
        guard !menusInstalled else { return }
        menusInstalled = true
        WispWebView.addContextMenuExtender { webView, menu in
            ConvenienceMenu.shared.extend(menu, for: webView)
        }
    }
}

/// A small JSON file in Application Support, readable only by you, written a moment after the last change.
@MainActor
final class PrivateJSONStore<Value: Codable & Equatable> {
    private(set) var value: Value
    private let url: URL
    private var pending: Task<Void, Never>?

    init(fileName: String, empty: Value) {
        url = Brand.applicationSupportURL.appendingPathComponent(fileName)
        if let data = try? Data(contentsOf: url), let decoded = try? JSONDecoder().decode(Value.self, from: data) {
            value = decoded
        } else {
            value = empty
        }
    }

    func change(_ edit: (inout Value) -> Void) {
        var copy = value
        edit(&copy)
        guard copy != value else { return }
        value = copy
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            self?.write()
        }
    }

    /// Writes a pending change now (at quit).
    func flush() {
        guard pending != nil else { return }
        write()
    }

    private func write() {
        pending?.cancel()
        pending = nil
        guard let data = try? JSONEncoder().encode(value) else { return }
        let manager = FileManager.default
        try? manager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if manager.createFile(atPath: url.path, contents: data, attributes: [.posixPermissions: 0o600]) == false {
            try? data.write(to: url, options: .atomic)
        }
    }
}
