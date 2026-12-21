import BrowserCore
import Foundation
import WebKit

/// What the Shields helper should build, written to a file the helper reads.
public struct ShieldsUpdateRequest: Codable, Sendable {
    /// Holds `state.json`, `sources/` (downloaded lists) and `compiled/` (the `WKContentRuleListStore`).
    public var directory: URL
    /// Keyed by `ShieldsGroup.rawValue`.
    public var groups: [String: [FilterListSource]]
    /// Check every list now, even ones checked recently.
    public var force: Bool

    public init(directory: URL, groups: [ShieldsGroup: [FilterListSource]], force: Bool) {
        self.directory = directory
        self.groups = Dictionary(uniqueKeysWithValues: groups.map { ($0.key.rawValue, $0.value) })
        self.force = force
    }

    var wanted: [ShieldsGroup: [FilterListSource]] {
        Dictionary(uniqueKeysWithValues: groups.compactMap { key, value in ShieldsGroup(rawValue: key).map { ($0, value) } })
    }
}

/// Downloads filter lists, converts them and compiles them into WebKit rule lists.
/// Runs in the short-lived helper process (`ShieldsHelper`), because conversion briefly needs ~200 MB that
/// macOS doesn't fully take back from a process; in the helper it's returned when the process exits.
public enum ShieldsUpdater {
    public enum Failure: Error, LocalizedError {
        case noLists(String)

        public var errorDescription: String? {
            switch self {
            case .noLists(let group): "Couldn't download the filter lists for \(group)."
            }
        }
    }

    /// Lists that look like a captive-portal page or an error rather than filters are rejected.
    static let minimumLines = 20

    @MainActor
    public static func run(_ request: ShieldsUpdateRequest, session: URLSession = .shared,
                           now: Date = .now) async throws -> ShieldsCompiledState {
        let files = ShieldsFiles(directory: request.directory)
        var state = files.loadState() ?? ShieldsCompiledState()
        // A new converter rebuilds everything; lists it no longer produces are deleted at the end.
        var orphans: Set<String> = []
        if state.converterVersion != ShieldsCompiledState.currentConverterVersion {
            orphans = Set(state.groups.values.flatMap(\.identifiers))
            state.converterVersion = ShieldsCompiledState.currentConverterVersion
            state.groups = [:]
        }
        let wanted = request.wanted
        let due = request.force ? Array(wanted.keys) : state.groupsNeedingUpdate(wanted, now: now)
        guard let store = WKContentRuleListStore(url: files.compiledDirectory) else { return state }

        var firstFailure: Error?
        for group in due.sorted(by: { $0.rawValue < $1.rawValue }) {
            let sources = wanted[group, default: []]
            var changed = state.groups[group.rawValue]?.sourceIDs != sources.map(\.id)
            for source in sources {
                if needsFetch(source, state: state, files: files, force: request.force, now: now),
                   try await fetch(source, files: files, state: &state, session: session, now: now) {
                    changed = true
                }
                // The files it pulls in (`!#include`) are downloaded and checked like lists of their own.
                guard source.followsIncludes, let text = files.text(for: source.id) else { continue }
                for child in FilterListIncludes.names(in: text).compactMap(source.included)
                where needsFetch(child, state: state, files: files, force: request.force, now: now) {
                    if try await fetch(child, files: files, state: &state, session: session, now: now, minimumLines: 1) {
                        changed = true
                    }
                }
            }
            guard changed || state.groups[group.rawValue] == nil else { continue }
            do {
                state.groups[group.rawValue] = try await compile(group, sources: sources, files: files, store: store,
                                                                 previous: state.groups[group.rawValue], now: now)
            } catch {
                firstFailure = firstFailure ?? error
            }
            try files.save(state)
        }
        try files.save(state)
        for identifier in orphans.subtracting(state.groups.values.flatMap(\.identifiers)) {
            try? await store.removeContentRuleList(forIdentifier: identifier)
        }
        if let firstFailure { throw firstFailure }
        return state
    }

    private static func needsFetch(_ source: FilterListSource, state: ShieldsCompiledState, files: ShieldsFiles,
                                   force: Bool, now: Date) -> Bool {
        let fresh = state.sources[source.id].map { now.timeIntervalSince($0.fetched) < ShieldsCompiledState.maxAge } ?? false
        return force || !fresh || !files.hasText(source.id)
    }

    /// Downloads one list if it changed (conditional GET). Returns whether the saved text changed.
    /// A failed download keeps the previous copy, so Shields keep working offline.
    @MainActor
    private static func fetch(_ source: FilterListSource, files: ShieldsFiles, state: inout ShieldsCompiledState,
                              session: URLSession, now: Date, minimumLines: Int = minimumLines) async throws -> Bool {
        var request = URLRequest(url: source.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        let previous = state.sources[source.id]
        if files.hasText(source.id) {
            if let etag = previous?.etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
            if let modified = previous?.lastModified { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        }
        guard let (data, response) = try? await session.data(for: request) else { return false }
        let http = response as? HTTPURLResponse
        if http?.statusCode == 304, var unchanged = previous {
            unchanged.fetched = now
            state.sources[source.id] = unchanged
            return false
        }
        // file:// URLs (tests) have no HTTP response.
        guard http == nil || http?.statusCode == 200,
              let text = String(data: data, encoding: .utf8), !text.hasPrefix("<") else { return false }
        let lines = text.reduce(into: 0) { count, character in if character.isNewline { count += 1 } }
        guard lines >= minimumLines, !text.isEmpty else { return false }
        try files.saveText(text, for: source.id)
        state.sources[source.id] = ShieldsCompiledState.Source(
            etag: http?.value(forHTTPHeaderField: "ETag"), lastModified: http?.value(forHTTPHeaderField: "Last-Modified"),
            fetched: now, lineCount: lines)
        return true
    }

    @MainActor
    private static func compile(_ group: ShieldsGroup, sources: [FilterListSource], files: ShieldsFiles,
                                store: WKContentRuleListStore, previous: ShieldsCompiledState.Group?,
                                now: Date) async throws -> ShieldsCompiledState.Group {
        let texts = sources.compactMap { source in files.expandedText(for: source).map { (source, $0) } }
        guard !texts.isEmpty else { throw Failure.noLists(group.rawValue) }
        // Conversion is CPU-bound (about a second for EasyList + EasyPrivacy), so it runs off the main thread.
        let documents = await Task.detached(priority: .utility) {
            var builder = ContentBlockerListBuilder()
            for (source, text) in texts { builder.add(source, text: text) }
            return builder.build()
        }.value
        try files.saveGenericHiding(documents.genericHiding, for: group)
        try files.saveScriptlets(documents.scriptlets, for: group)
        var identifiers: [String] = []
        for document in documents.documents {
            let identifier = "\(group.rawValue).\(document.name)"
            try await compileSkippingInvalidRules(identifier, json: document.json, store: store)
            identifiers.append(identifier)
        }
        for stale in previous?.identifiers ?? [] where !identifiers.contains(stale) {
            try? await store.removeContentRuleList(forIdentifier: stale)
        }
        return ShieldsCompiledState.Group(sourceIDs: sources.map(\.id), identifiers: identifiers,
                                          ruleCount: documents.stats.ruleCount, compiled: now)
    }

    /// WebKit rejects a whole list if one rule's regex is beyond it, and the converter can't predict every
    /// case. So if a list fails, find the rules that fail on their own (by halving) and compile without them.
    /// That costs a few extra seconds in the helper, only when it happens.
    @MainActor
    static func compileSkippingInvalidRules(_ identifier: String, json: String, store: WKContentRuleListStore) async throws {
        do {
            _ = try await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json)
            return
        } catch {
            guard let rules = try? JSONSerialization.jsonObject(with: Data(json.utf8)) as? [Any], rules.count > 1 else {
                throw error
            }
            let probe = "\(identifier).probe"
            var invalid = Set<Int>()
            func compiles(_ range: Range<Int>) async -> Bool {
                guard let data = try? JSONSerialization.data(withJSONObject: Array(rules[range])),
                      let text = String(data: data, encoding: .utf8) else { return false }
                return (try? await store.compileContentRuleList(forIdentifier: probe, encodedContentRuleList: text)) != nil
            }
            func search(_ range: Range<Int>) async {
                if await compiles(range) { return }
                if range.count == 1 { invalid.insert(range.lowerBound); return }
                let middle = range.lowerBound + range.count / 2
                await search(range.lowerBound..<middle)
                await search(middle..<range.upperBound)
            }
            await search(0..<rules.count)
            try? await store.removeContentRuleList(forIdentifier: probe)
            let kept = rules.enumerated().filter { !invalid.contains($0.offset) }.map(\.element)
            guard !invalid.isEmpty, invalid.count < rules.count / 10,
                  let data = try? JSONSerialization.data(withJSONObject: kept),
                  let text = String(data: data, encoding: .utf8) else { throw error }
            _ = try await store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: text)
        }
    }
}

/// The Shields folder on disk.
public struct ShieldsFiles: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    public static var standard: ShieldsFiles {
        ShieldsFiles(directory: Brand.applicationSupportURL.appendingPathComponent("Shields", isDirectory: true))
    }

    public var compiledDirectory: URL { directory.appendingPathComponent("compiled", isDirectory: true) }
    var sourcesDirectory: URL { directory.appendingPathComponent("sources", isDirectory: true) }
    var stateURL: URL { directory.appendingPathComponent("state.json") }

    public func loadState() -> ShieldsCompiledState? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? JSONDecoder().decode(ShieldsCompiledState.self, from: data)
    }

    func save(_ state: ShieldsCompiledState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(state).write(to: stateURL, options: .atomic)
    }

    func genericHidingURL(for group: ShieldsGroup) -> URL {
        directory.appendingPathComponent("generic-hiding-\(group.rawValue).json")
    }

    func saveGenericHiding(_ index: GenericHidingIndex, for group: ShieldsGroup) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(index).write(to: genericHidingURL(for: group), options: .atomic)
    }

    func scriptletsURL(for group: ShieldsGroup) -> URL {
        directory.appendingPathComponent("scriptlets-\(group.rawValue).json")
    }

    func saveScriptlets(_ index: ScriptletIndex, for group: ShieldsGroup) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(index).write(to: scriptletsURL(for: group), options: .atomic)
    }

    public func loadScriptlets(for group: ShieldsGroup) -> ScriptletIndex? {
        guard let data = try? Data(contentsOf: scriptletsURL(for: group)) else { return nil }
        return try? JSONDecoder().decode(ScriptletIndex.self, from: data)
    }

    public func loadGenericHiding(for group: ShieldsGroup) -> GenericHidingIndex? {
        guard let data = try? Data(contentsOf: genericHidingURL(for: group)) else { return nil }
        return try? JSONDecoder().decode(GenericHidingIndex.self, from: data)
    }

    func hasText(_ id: String) -> Bool {
        FileManager.default.fileExists(atPath: sourcesDirectory.appendingPathComponent("\(id).txt").path)
    }

    func text(for id: String) -> String? {
        try? String(contentsOf: sourcesDirectory.appendingPathComponent("\(id).txt"), encoding: .utf8)
    }

    /// A list's text with the files it includes put in place (the ones downloaded so far).
    func expandedText(for source: FilterListSource) -> String? {
        guard let main = text(for: source.id) else { return nil }
        guard source.followsIncludes else { return main }
        return FilterListIncludes.expand(main) { name in source.included(name).flatMap { self.text(for: $0.id) } }
    }

    func saveText(_ text: String, for id: String) throws {
        try FileManager.default.createDirectory(at: sourcesDirectory, withIntermediateDirectories: true)
        try Data(text.utf8).write(to: sourcesDirectory.appendingPathComponent("\(id).txt"), options: .atomic)
    }
}
