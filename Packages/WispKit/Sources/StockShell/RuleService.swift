import BrowserCore
import WebEngine
import WebKit

/// Only the downloaded helper knows how to fetch and build the lists. The host hands the
/// resulting WebKit objects to new and existing profiles, including private windows.
@MainActor @Observable
final class RuleService {
    static let flag = "--wisp-mod-rules"
    static var folder: URL { Brand.applicationSupportURL.appending(path: "ModRules") }
    var status = ""
    private var profiles: () -> [WebProfile] = { [] }
    private var worker: Process?
    private var task: Task<Void, Never>?
    private var rules: [WKContentRuleList] = []
    private var hiding = GenericHidingIndex()
    private var scriptlets = ScriptletIndex()
    private var revision = 0

    static func helper(feed: ModFeed, root: URL) -> Never {
        Task {
            do {
                guard let item = feed.items.first(where: { $0.kind == .rules }) else { exit(1) }
                let data = try await ModFiles(root: root, feed: feed).verified(item)
                let ptr = try NativeTool.symbol(item, data: data, name: "WispCompileRulesV1")
                typealias Compile = @convention(c) (NSURL) -> Void
                unsafeBitCast(ptr, to: Compile.self)(folder as NSURL)
            } catch { exit(1) }
        }
        RunLoop.main.run()
        exit(1)
    }

    func start(profiles: @escaping () -> [WebProfile]) {
        self.profiles = profiles
        status = "Preparing filter lists…"
        task = Task {
            await load()
            while !Task.isCancelled {
                let process = Process()
                process.executableURL = Bundle.main.executableURL
                process.arguments = [Self.flag]
                worker = process
                let ok = await withCheckedContinuation { continuation in
                    process.terminationHandler = { child in continuation.resume(returning: child.terminationStatus == 0) }
                    do { try process.run() } catch { continuation.resume(returning: false) }
                }
                guard !Task.isCancelled else { return }
                worker = nil
                await load()
                if !ok && rules.isEmpty { status = "No filters available. Check your connection and re-enable Shields." }
                try? await Task.sleep(for: .seconds(ok ? 86400 : 900))
            }
        }
    }

    private func load() async {
        let root = Self.folder
        let (ids, cosmetic, scripts) = await Task.detached {
            func read<T: Decodable>(_ file: String) -> T? {
                guard let bytes = try? Data(contentsOf: root.appending(path: file)) else { return nil }
                return try? JSONDecoder().decode(T.self, from: bytes)
            }
            let state: ShieldsCompiledState? = read("state.json")
            return (state?.groups["blocking"]?.identifiers ?? [],
                    read("generic-hiding-blocking.json") ?? GenericHidingIndex(),
                    read("scriptlets-blocking.json") ?? ScriptletIndex())
        }.value
        guard !Task.isCancelled, !ids.isEmpty, let store = WKContentRuleListStore(url: root.appending(path: "compiled")) else { return }
        var result: [WKContentRuleList] = []
        for id in ids {
            if let list = try? await store.contentRuleList(forIdentifier: id) { result.append(list) }
        }
        guard !Task.isCancelled, !result.isEmpty else { return }
        rules = result
        hiding = cosmetic
        scriptlets = scripts
        status = "Blocking ads and trackers"
        revision += 1
        for profile in profiles() { apply(profile) }
    }

    func apply(_ profile: WebProfile) {
        guard revision > 0 else { return }
        profile.setShieldsRules(rules, genericHiding: hiding, scriptlets: scriptlets, version: revision)
        profile.setUserScript(hiding.isEmpty ? nil : ShieldsCosmeticScript.make(), named: ShieldsCosmeticScript.name, requiresShields: true)
    }

    func stop() {
        task?.cancel()
        if let worker, worker.isRunning { worker.terminate() }
        rules = []
        hiding = GenericHidingIndex()
        scriptlets = ScriptletIndex()
        revision += 1
        for profile in profiles() { apply(profile) }
        status = ""
    }

    func clear() async throws {
        await task?.value
        let root = Self.folder
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }
}
