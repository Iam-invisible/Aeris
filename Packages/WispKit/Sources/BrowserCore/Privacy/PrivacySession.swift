import Foundation

/// A short, window-local record. No clipboard data, paths, or website content.
public struct PrivacyReceipt: Identifiable, Sendable {
    public let id = UUID()
    public let date: Date
    public let host, activity, result: String
    public let isExtension: Bool
}

/// A time limit on one permission in one tab, scoped to the requesting origin.
public struct TimedPermission: Identifiable, Sendable {
    public let id = UUID()
    public let tab: UUID
    public let site: String
    public let permission: SitePermission
    public let expires: Date
}

/// Policy for short-lived grants and receipts. A remembered block always takes precedence.
public struct PrivacySession {
    public private(set) var receipts: [PrivacyReceipt] = []
    public private(set) var grants: [TimedPermission] = []
    public init() {}

    public mutating func record(_ host: String, _ activity: String, _ result: String, extensionEvent: Bool = false,
                                now: Date = .now) {
        if let last = receipts.last, last.host == host, last.activity == activity, last.result == result,
           last.isExtension == extensionEvent, now.timeIntervalSince(last.date) < 2 { return }
        receipts.append(.init(date: now, host: String(host.prefix(255)), activity: String(activity.prefix(120)),
                              result: String(result.prefix(120)), isExtension: extensionEvent))
        if receipts.count > 200 { receipts.removeFirst() }
    }

    public mutating func clear(extensions: Bool) { receipts.removeAll { $0.isExtension == extensions } }

    public mutating func allow(_ request: SitePermissionRequest, tab: UUID, until end: Date, saved: SitePermissions) {
        guard request.canRemember, let site = request.site, saved.decide(request) != .deny else { return }
        for permission in request.permissions where saved.choice(for: permission, on: site) == .ask {
            grants.removeAll { $0.tab == tab && $0.site == site && $0.permission == permission }
            grants.append(.init(tab: tab, site: site, permission: permission, expires: end))
        }
    }

    public func covers(_ request: SitePermissionRequest, tab: UUID, saved: SitePermissions, now: Date = .now) -> Bool {
        guard request.canRemember, let site = request.site, saved.decide(request) != .deny else { return false }
        return request.permissions.allSatisfy { permission in
            saved.choice(for: permission, on: site) == .always || grants.contains {
                $0.tab == tab && $0.site == site && $0.permission == permission && $0.expires > now
            }
        }
    }

    public mutating func remove(where matches: (TimedPermission) -> Bool) { grants.removeAll(where: matches) }
}
