import BrowserCore
import Foundation
import Observation
import WebKit

/// The app's side of Shields: loads the compiled rule lists the settings ask for, hands them to the web
/// profiles, and keeps them current by running the helper process in the background (at most every few
/// days per list, using conditional requests).
@MainActor
@Observable
public final class ShieldsService {
    public enum Status: Equatable, Sendable {
        case idle
        case updating
        case failed(String)
    }

    public private(set) var status: Status = .idle
    /// Rules in the lists currently in use.
    public private(set) var activeRuleCount = 0
    /// When the lists in use were last checked for updates.
    public private(set) var lastChecked: Date?
    /// True once compiled lists for the current settings exist (false on first launch until the download ends).
    public private(set) var isReady = false

    /// Called with the rules to install, whenever they change. Empty when Shields are off.
    @ObservationIgnored public var onRulesChanged: (([WKContentRuleList], GenericHidingIndex, ScriptletIndex) -> Void)?
    /// False in benchmark mode: use what's compiled, never download or rebuild.
    @ObservationIgnored public var allowsUpdates = true

    @ObservationIgnored private let files: ShieldsFiles
    @ObservationIgnored private var store: WKContentRuleListStore?
    @ObservationIgnored private var wanted: [ShieldsGroup: [FilterListSource]] = [:]
    @ObservationIgnored private var state = ShieldsCompiledState()
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    @ObservationIgnored private var rerunAfterUpdate: Bool?
    @ObservationIgnored private var periodicTask: Task<Void, Never>?

    public init(files: ShieldsFiles = .standard) {
        self.files = files
    }

    /// Switches to the lists the settings want: installs what's already compiled right away, then updates
    /// in the background if anything is missing or due.
    public func configure(_ wanted: [ShieldsGroup: [FilterListSource]]) async {
        let changed = wanted != self.wanted || store == nil
        self.wanted = wanted
        if changed { await installCompiled() }
        update(force: false)
        startPeriodicChecks()
    }

    /// Checks every list now ("Update now" in Settings).
    public func updateNow() { update(force: true) }

    private func installCompiled() async {
        state = files.loadState() ?? ShieldsCompiledState()
        let wanted = self.wanted
        if store == nil {
            try? FileManager.default.createDirectory(at: files.compiledDirectory, withIntermediateDirectories: true)
            store = WKContentRuleListStore(url: files.compiledDirectory)
        }
        var lists: [WKContentRuleList] = []
        for identifier in state.identifiers(for: wanted) {
            if let list = try? await store?.contentRuleList(forIdentifier: identifier) { lists.append(list) }
        }
        let files = self.files
        let groups = Array(wanted.keys)
        // A few MB of JSON: decoded off the main thread.
        let (genericHiding, scriptlets) = await Task.detached(priority: .userInitiated) {
            var hiding = GenericHidingIndex(), scriptlets = ScriptletIndex()
            for group in groups {
                if let part = files.loadGenericHiding(for: group) { hiding.merge(part) }
                if let part = files.loadScriptlets(for: group) { scriptlets.merge(part) }
            }
            return (hiding, scriptlets)
        }.value
        guard wanted == self.wanted else { return } // settings changed while loading
        isReady = wanted.isEmpty || !lists.isEmpty
        activeRuleCount = lists.isEmpty ? 0 : state.ruleCount(for: wanted)
        lastChecked = state.lastChecked(for: wanted)
        onRulesChanged?(lists, genericHiding, scriptlets)
    }

    private func update(force: Bool) {
        guard allowsUpdates, !wanted.isEmpty else { return }
        if updateTask != nil {
            rerunAfterUpdate = (rerunAfterUpdate ?? false) || force
            return
        }
        guard force || !state.groupsNeedingUpdate(wanted, now: .now).isEmpty else { return }
        status = .updating
        let request = ShieldsUpdateRequest(directory: files.directory, groups: wanted, force: force)
        updateTask = Task { @MainActor [weak self] in
            var failure: String?
            do {
                try await ShieldsHelper.runOutOfProcess(request)
            } catch {
                failure = error.localizedDescription
            }
            guard let self else { return }
            self.updateTask = nil
            await self.installCompiled()
            self.status = failure.map { .failed($0) } ?? .idle
            if let again = self.rerunAfterUpdate {
                self.rerunAfterUpdate = nil
                self.update(force: again)
            }
        }
    }

    /// Wakes a few times a day to see if lists are due (cheap: it only compares dates). Retries sooner after a
    /// failed download, e.g. when the first launch happened offline.
    private func startPeriodicChecks() {
        guard periodicTask == nil else { return }
        periodicTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let failed: Bool = if case .failed = self?.status { true } else { false }
                try? await Task.sleep(for: .seconds(failed ? 15 * 60 : 6 * 3600), tolerance: .seconds(10 * 60))
                guard let self else { return }
                self.update(force: false)
            }
        }
    }
}
