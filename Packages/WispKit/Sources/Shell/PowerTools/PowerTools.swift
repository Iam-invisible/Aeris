import AppKit
import Boosts
import BrowserCore
import Notes
import Observation
import WebEngine
import WebKit

/// The power tools every window shares: boosts, notes, clipboard history and the focus session. Each store
/// is made the first time it's needed (boosts at launch only if there are any), so tools you don't use cost
/// nothing.
@MainActor
@Observable
final class PowerTools {
    @ObservationIgnored let settings: SettingsStore
    /// The focus session, while one is on.
    private(set) var focus: FocusSession?
    /// Sites opened anyway during this focus session.
    @ObservationIgnored private var allowedDuringFocus: Set<String> = []
    @ObservationIgnored private var focusTimer: Task<Void, Never>?
    @ObservationIgnored private var loadedBoosts: BoostStore?
    @ObservationIgnored private var loadedNotes: NotesStore?
    /// Daily site limits' time counter, while a limit is set and Focus is on.
    private(set) var siteTime: SiteTimeTracker?
    /// Hands the tracker what it needs from the windows (AppController).
    @ObservationIgnored var configureSiteTime: (SiteTimeTracker) -> Void = { _ in }
    /// Clipboard history, while it's on.
    private(set) var clipboard: ClipboardWatcher?
    /// Whether the window in front is private, so clipboard history skips what's copied there (AppController).
    @ObservationIgnored var isPrivateWindowInFront: () -> Bool = { false }
    /// Brings open pages up to date after a boost changed (AppController).
    @ObservationIgnored var boostsChanged: (BoostStore) -> Void = { _ in }
    /// Study tools (flashcard decks, study sessions, lecture speeds), made the first time one is used.
    /// Observed, so the sidebar's study ring appears as soon as a session starts the study tools.
    private var loadedStudy: StudyTools?

    init(settings: SettingsStore) {
        self.settings = settings
    }

    // MARK: Boosts

    var boosts: BoostStore {
        if let loadedBoosts { return loadedBoosts }
        let store = BoostStore(fileURL: Brand.applicationSupportURL.appendingPathComponent("boosts.json"))
        store.onChange = { [weak self, weak store] boosts in
            WebProfile.setFeatureScript(BoostScript.userScript(boosts: boosts), named: BoostScript.scriptName)
            if let self, let store { self.boostsChanged(store) }
        }
        loadedBoosts = store
        return store
    }

    /// Installs the boosts' page script, or removes it. At launch the file is only read if it exists.
    func applyBoosts(_ on: Bool) {
        let file = Brand.applicationSupportURL.appendingPathComponent("boosts.json")
        guard on else {
            WebProfile.setFeatureScript(nil, named: BoostScript.scriptName)
            return
        }
        guard loadedBoosts != nil || FileManager.default.fileExists(atPath: file.path) else { return }
        WebProfile.setFeatureScript(BoostScript.userScript(boosts: boosts.boosts), named: BoostScript.scriptName)
    }

    // MARK: Notes and clipboard

    var notes: NotesStore {
        if let loadedNotes { return loadedNotes }
        let store = NotesStore(fileURL: Brand.applicationSupportURL.appendingPathComponent("notes.json"))
        loadedNotes = store
        return store
    }

    /// Starts or stops clipboard history (Notes and clipboard on, and its setting on).
    func applyClipboard(_ on: Bool) {
        if on, clipboard == nil {
            let watcher = ClipboardWatcher()
            watcher.mayRecord = { [weak self] in !(self?.isPrivateWindowInFront() ?? true) }
            clipboard = watcher
        } else if !on, let clipboard {
            clipboard.stop()
            self.clipboard = nil
        }
    }

    // MARK: Study

    var study: StudyTools {
        if let loadedStudy { return loadedStudy }
        let tools = StudyTools(settings: settings)
        tools.blockingChanged = { [weak self] in self?.applyFocusBlocking() }
        loadedStudy = tools
        return tools
    }

    /// The study tools if they were ever used (nothing is made just to ask).
    var studyIfLoaded: StudyTools? { loadedStudy }

    // MARK: Focus

    var isFocusing: Bool { focus != nil }

    func startFocus(_ duration: FocusDuration? = nil) {
        let duration = duration ?? settings.settings.focusDuration
        let session = FocusSession(start: Date(), duration: duration)
        focus = session
        allowedDuringFocus = []
        applyFocusBlocking()
        focusTimer?.cancel()
        if let ends = session.ends {
            focusTimer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(max(ends.timeIntervalSinceNow, 0)))
                guard !Task.isCancelled else { return }
                self?.endFocus()
            }
        }
    }

    func endFocus() {
        focusTimer?.cancel()
        focusTimer = nil
        focus = nil
        allowedDuringFocus = []
        applyFocusBlocking()
    }

    /// Starts or stops counting time on limited sites (a limit is set and Focus is on).
    func applySiteLimits() {
        let current = settings.settings
        if current.isEnabled(.focus), !current.siteLimits.isEmpty {
            if siteTime == nil {
                let tracker = SiteTimeTracker(settings: settings)
                configureSiteTime(tracker)
                siteTime = tracker
            }
            siteTime?.start()
        } else if let siteTime {
            siteTime.stop()
            self.siteTime = nil
        }
        applyFocusBlocking()
    }

    /// Blocks the distracting sites while a session is on and the setting allows it, and limited sites once
    /// their time is up.
    func applyFocusBlocking() {
        let current = settings.settings
        let focusCheck: ((URL) -> FocusBlock?)?
        if focus == nil, let check = loadedStudy?.focusCheck(sites: Set(current.focusSites),
                                                              allowed: { [weak self] in self?.allowedDuringFocus ?? [] }) {
            focusCheck = check // a study session's work block blocks like Focus does
        } else if let focus, current.focusBlocksSites, current.isEnabled(.focus), !current.focusSites.isEmpty {
            let sites = Set(current.focusSites)
            focusCheck = { [weak self] url in
                guard let self, FocusBlocklist.isBlocked(url, sites: sites),
                      !FocusBlocklist.isBlocked(url, sites: self.allowedDuringFocus) else { return nil }
                let site = url.host().map(DarkPagesPolicy.site(for:)) ?? url.absoluteString
                let when = focus.ends.map { "Your focus session ends at \($0.formatted(date: .omitted, time: .shortened))." }
                    ?? "Focus is on until you turn it off."
                return FocusBlock(icon: "🌙", title: "You're focusing",
                                  message: "\(site) is on your list of distracting sites. \(when)",
                                  allowTitle: "Open anyway")
            }
        } else {
            focusCheck = nil
        }
        let limits = siteTime
        guard focusCheck != nil || limits != nil else {
            FocusBlocking.check = nil
            FocusBlocking.allow = nil
            return
        }
        FocusBlocking.check = { url in focusCheck?(url) ?? limits?.block(for: url) }
        let focusSites = Set(current.focusSites)
        FocusBlocking.allow = { [weak self] url in
            if focusCheck?(url) == nil, let limits, limits.isOutOfTime(url) {
                limits.takeMoreTime(for: url)
                return
            }
            guard let host = url.host()?.lowercased() else { return }
            let site = focusSites.first { host == $0 || host.hasSuffix("." + $0) } ?? host
            self?.allowedDuringFocus.insert(site)
        }
    }

    /// Writes anything waiting (quitting).
    func flush() {
        loadedBoosts?.flush()
        loadedNotes?.flush()
        loadedStudy?.flush()
    }
}

/// What the panel beside the page shows.
enum SidePanel: Equatable {
    case notes, boost, assistant, study, lecture

    var feature: BrowserFeature {
        switch self {
        case .notes: .notes
        case .boost: .boosts
        case .assistant: .assistant
        case .study: .quiz
        case .lecture: .lectureMode
        }
    }
}
