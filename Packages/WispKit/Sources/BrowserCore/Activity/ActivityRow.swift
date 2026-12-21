import Foundation

/// One row in the Activity Monitor window: a tab, or one of the browser's own processes.
public struct ActivityRow: Identifiable, Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case tab(ActivityTab)
        /// Wisp itself (plus any WebKit helpers that aren't pages, networking or graphics).
        case browser
        case networking
        case gpu
        /// Web content processes no listed tab uses (e.g. extension pages or pre-rendered pages), summed.
        case otherWebContent(count: Int)
    }

    /// "tab:<uuid>", "browser", "networking", "gpu" or "other".
    public var id: String
    public var kind: Kind
    /// Bytes; nil for asleep tabs and tabs with no known process.
    public var memory: UInt64?
    /// Percent of one core; nil with no earlier sample.
    public var cpuPercent: Double?
    /// How many other listed tabs share this tab's process (0 for non-tab rows).
    public var sharedWith: Int

    public init(id: String, kind: Kind, memory: UInt64?, cpuPercent: Double?, sharedWith: Int = 0) {
        self.id = id
        self.kind = kind
        self.memory = memory
        self.cpuPercent = cpuPercent
        self.sharedWith = sharedWith
    }
}
