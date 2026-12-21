import Foundation

/// Something a site has to ask for before it can use it.
public enum SitePermission: String, CaseIterable, Sendable {
    case camera, microphone, location

    public var displayName: String {
        switch self {
        case .camera: "Camera"
        case .microphone: "Microphone"
        case .location: "Location"
        }
    }

    /// "camera and microphone", for the question.
    public static func phrase(_ permissions: Set<SitePermission>) -> String {
        allCases.filter(permissions.contains).map { $0.displayName.lowercased() }.joined(separator: " and ")
    }
}

/// What a site gets when it asks. Only Always and Never are remembered; Ask is the absence of an answer.
public enum SitePermissionChoice: String, CaseIterable, Sendable {
    case ask, always, never

    public var displayName: String {
        switch self {
        case .ask: "Ask"
        case .always: "Always"
        case .never: "Never"
        }
    }
}

/// One site asking, in plain values so the rules can be tested without a web view.
public struct SitePermissionRequest: Equatable, Sendable {
    public let permissions: Set<SitePermission>
    /// The site of the page or frame that asked (`SitePermissions.site`); nil when an answer can't be remembered.
    public let site: String?
    /// The host to name in the question.
    public let host: String
    /// The site of the page in the tab, when the one asking is another site's frame inside it.
    public let embeddedIn: String?
    public let isPrivate: Bool

    public init(permissions: Set<SitePermission>, site: String?, host: String, embeddedIn: String? = nil, isPrivate: Bool) {
        self.permissions = permissions
        self.site = site
        self.host = host
        self.embeddedIn = embeddedIn
        self.isPrivate = isPrivate
    }

    /// Whether Always and Never can be offered. Not in private windows, which leave nothing behind, and not for a
    /// frame inside another site, where "always for this site" would be unclear about which one it means.
    public var canRemember: Bool { site != nil && embeddedIn == nil && !isPrivate }
}

/// The sites you answered Always or Never, for the camera, microphone and location.
///
/// Answers belong to one exact address: `meet.example.com` says nothing about `example.com`, since a subdomain can
/// be someone else's (`user.github.io`).
public struct SitePermissions: Equatable, Sendable {
    public enum Decision: Equatable, Sendable { case allow, deny, ask }

    /// One remembered answer, for the list in Settings.
    public struct Entry: Identifiable, Equatable, Sendable {
        public let site: String
        public let permission: SitePermission
        public let choice: SitePermissionChoice
        public var id: String { "\(site) \(permission.rawValue)" }
    }

    private var sites: [String: [SitePermission: SitePermissionChoice]] = [:]

    public init() {}

    /// The name answers are saved under: the host for an ordinary https site, the full origin for another port or
    /// this Mac's own servers. Nil for plain http, where anyone on the network could pose as the site.
    public static func site(scheme: String, host: String, port: Int?) -> String? {
        let scheme = scheme.lowercased(), host = host.lowercased()
        guard !host.isEmpty else { return nil }
        let isLocal = ["localhost", "127.0.0.1", "::1", "[::1]"].contains(host) || host.hasSuffix(".localhost")
        guard scheme == "https" || (scheme == "http" && isLocal) else { return nil }
        let defaultPort = scheme == "https" ? 443 : 80
        let port = port.flatMap { $0 == 0 || $0 == defaultPort ? nil : $0 }
        if scheme == "https", port == nil { return host }
        let bracketed = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
        return "\(scheme)://\(bracketed)" + (port.map { ":\($0)" } ?? "")
    }

    public static func site(for url: URL?) -> String? {
        guard let url, let scheme = url.scheme, let host = url.host() else { return nil }
        return site(scheme: scheme, host: host, port: url.port)
    }

    public func choice(for permission: SitePermission, on site: String) -> SitePermissionChoice {
        sites[site]?[permission] ?? .ask
    }

    public mutating func set(_ choice: SitePermissionChoice, for permission: SitePermission, on site: String) {
        sites[site, default: [:]][permission] = choice == .ask ? nil : choice
        if sites[site]?.isEmpty == true { sites[site] = nil }
    }

    public mutating func removeAll() { sites = [:] }

    public var isEmpty: Bool { sites.isEmpty }

    /// Every remembered answer, by site and then camera, microphone, location.
    public var entries: [Entry] {
        sites.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }.flatMap { site in
            SitePermission.allCases.compactMap { permission in
                sites[site]?[permission].map { Entry(site: site, permission: permission, choice: $0) }
            }
        }
    }

    /// Never always wins, in private windows and for frames inside a site you said Never to. Always only counts for
    /// the site itself, outside private windows, and when it covers everything being asked for.
    public func decide(_ request: SitePermissionRequest) -> Decision {
        for site in [request.site, request.embeddedIn].compactMap({ $0 })
        where request.permissions.contains(where: { choice(for: $0, on: site) == .never }) { return .deny }
        guard request.canRemember, let site = request.site, !request.permissions.isEmpty,
              request.permissions.allSatisfy({ choice(for: $0, on: site) == .always }) else { return .ask }
        return .allow
    }
}

extension SitePermissions: Codable {
    /// Plain strings, and unknown ones are skipped: an answer added by a newer Wisp mustn't make an older one
    /// throw away every Never.
    public init(from decoder: Decoder) throws {
        let saved = try decoder.singleValueContainer().decode([String: [String: String]].self)
        for (site, answers) in saved {
            for (key, value) in answers {
                guard let permission = SitePermission(rawValue: key), let choice = SitePermissionChoice(rawValue: value) else { continue }
                set(choice, for: permission, on: site)
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(sites.mapValues { answers in
            Dictionary(uniqueKeysWithValues: answers.map { ($0.key.rawValue, $0.value.rawValue) })
        })
    }
}
