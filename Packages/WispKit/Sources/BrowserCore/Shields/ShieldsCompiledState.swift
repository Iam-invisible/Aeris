import Foundation

/// What's been downloaded and compiled, saved next to the compiled lists (`state.json`). Both the app and
/// the Shields helper process read it; only the helper writes it.
public struct ShieldsCompiledState: Codable, Equatable, Sendable {
    /// Bump when the converter changes output, so existing installs rebuild their lists.
    public static let currentConverterVersion = 8
    /// EasyList asks clients to check every 4 days.
    public static let maxAge: TimeInterval = 4 * 24 * 3600

    public struct Source: Codable, Equatable, Sendable {
        public var etag: String?
        public var lastModified: String?
        public var fetched: Date
        public var lineCount: Int

        public init(etag: String?, lastModified: String?, fetched: Date, lineCount: Int) {
            self.etag = etag
            self.lastModified = lastModified
            self.fetched = fetched
            self.lineCount = lineCount
        }
    }

    public struct Group: Codable, Equatable, Sendable {
        public var sourceIDs: [String]
        /// `WKContentRuleListStore` identifiers, e.g. "blocking.network-0".
        public var identifiers: [String]
        public var ruleCount: Int
        public var compiled: Date

        public init(sourceIDs: [String], identifiers: [String], ruleCount: Int, compiled: Date) {
            self.sourceIDs = sourceIDs
            self.identifiers = identifiers
            self.ruleCount = ruleCount
            self.compiled = compiled
        }
    }

    public var converterVersion = currentConverterVersion
    public var sources: [String: Source] = [:]
    public var groups: [String: Group] = [:]

    public init() {}

    /// Groups that are missing, built from other lists or an older converter, or whose lists are due a check.
    public func groupsNeedingUpdate(_ wanted: [ShieldsGroup: [FilterListSource]], now: Date) -> [ShieldsGroup] {
        wanted.keys.sorted { $0.rawValue < $1.rawValue }.filter { group in
            guard converterVersion == Self.currentConverterVersion, let built = groups[group.rawValue] else { return true }
            let ids = wanted[group, default: []].map(\.id)
            if built.sourceIDs != ids { return true }
            return ids.contains { id in
                guard let source = sources[id] else { return true }
                return now.timeIntervalSince(source.fetched) > Self.maxAge
            }
        }
    }

    /// Compiled identifiers for the wanted groups that exist now (possibly slightly stale).
    public func identifiers(for wanted: [ShieldsGroup: [FilterListSource]]) -> [String] {
        wanted.keys.sorted { $0.rawValue < $1.rawValue }.flatMap { groups[$0.rawValue]?.identifiers ?? [] }
    }

    public func ruleCount(for wanted: [ShieldsGroup: [FilterListSource]]) -> Int {
        wanted.keys.reduce(0) { $0 + (groups[$1.rawValue]?.ruleCount ?? 0) }
    }

    /// When the wanted lists were last checked (the oldest of them).
    public func lastChecked(for wanted: [ShieldsGroup: [FilterListSource]]) -> Date? {
        let dates = wanted.values.flatMap { $0 }.compactMap { sources[$0.id]?.fetched }
        return dates.min()
    }
}
