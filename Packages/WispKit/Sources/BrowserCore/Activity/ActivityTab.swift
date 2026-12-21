import Foundation

/// A tab as the Activity Monitor window sees it: enough to label the row and find its web process.
/// The Shell fills these in from its windows; BrowserCore never sees the web views themselves.
public struct ActivityTab: Equatable, Sendable {
    public var id: UUID
    public var windowID: UUID
    public var title: String
    public var host: String?
    public var isPrivate: Bool
    public var isAsleep: Bool
    public var isAudible: Bool
    public var isVisible: Bool
    public var hasPage: Bool
    /// The tab's WebContent process; nil when unknown or asleep.
    public var pid: Int32?

    public init(id: UUID, windowID: UUID, title: String, host: String?, isPrivate: Bool, isAsleep: Bool,
                isAudible: Bool, pid: Int32?, isVisible: Bool = false, hasPage: Bool = true) {
        self.id = id
        self.windowID = windowID
        self.title = title
        self.host = host
        self.isPrivate = isPrivate
        self.isAsleep = isAsleep
        self.isAudible = isAudible
        self.pid = pid
        self.isVisible = isVisible
        self.hasPage = hasPage && !isAsleep
    }
}
