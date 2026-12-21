import Foundation

/// One release in a Sparkle update feed (what Proton VPN's app reads to update itself).
public struct SparkleRelease: Equatable, Sendable {
    public var title: String
    /// "6.5.2"
    public var version: String
    /// nil for the stable channel; "beta" and others are skipped.
    public var channel: String?
    /// "14.0"
    public var minimumSystemVersion: String?
    public var url: URL
    public var length: Int64?
    /// Base64 Ed25519 signature of the download, checked against the app's own public key.
    public var edSignature: String?
    /// Hex SHA-256 of the download, when the feed has one.
    public var sha256: String?
}

/// Reads a Sparkle appcast.
///
/// Why: Wisp installs Proton VPN from the same feed the app updates itself from
/// (`SUFeedURL` in its Info.plist), so it gets the current release, and can check the download against Proton's
/// signature before anything is opened.
public enum SparkleFeed {
    public static func releases(in data: Data) -> [SparkleRelease] {
        let reader = AppcastReader()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = false
        parser.delegate = reader
        parser.parse()
        return reader.releases
    }

    /// The newest stable release this Mac can run (feeds list newest first, but the order isn't trusted).
    public static func latestStable(in releases: [SparkleRelease], systemVersion: OperatingSystemVersion) -> SparkleRelease? {
        releases
            .filter { $0.channel == nil || $0.channel?.isEmpty == true }
            .filter { release in
                guard let minimum = release.minimumSystemVersion else { return true }
                return compare(version(minimum), systemVersion) != .orderedDescending
            }
            .max { compare(version($0.version), version($1.version)) == .orderedAscending }
    }

    static func version(_ text: String) -> OperatingSystemVersion {
        let parts = text.split(separator: "-").first.map { $0.split(separator: ".").map { Int($0) ?? 0 } } ?? []
        return OperatingSystemVersion(majorVersion: parts.count > 0 ? parts[0] : 0,
                                      minorVersion: parts.count > 1 ? parts[1] : 0,
                                      patchVersion: parts.count > 2 ? parts[2] : 0)
    }

    static func compare(_ a: OperatingSystemVersion, _ b: OperatingSystemVersion) -> ComparisonResult {
        for (x, y) in [(a.majorVersion, b.majorVersion), (a.minorVersion, b.minorVersion), (a.patchVersion, b.patchVersion)] where x != y {
            return x < y ? .orderedAscending : .orderedDescending
        }
        return .orderedSame
    }
}

/// XMLParser's delegate for `SparkleFeed`: one release per `<item>` with an `<enclosure>`.
private final class AppcastReader: NSObject, XMLParserDelegate {
    var releases: [SparkleRelease] = []
    private var inItem = false
    private var text = ""
    private var title = ""
    private var channel: String?
    private var minimum: String?
    private var enclosure: [String: String]?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        text = ""
        switch name {
        case "item":
            inItem = true
            title = ""
            channel = nil
            minimum = nil
            enclosure = nil
        case "enclosure" where inItem:
            enclosure = attributes
        default: break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inItem else { return }
        switch name {
        case "title": title = value
        case "sparkle:channel": channel = value
        case "sparkle:minimumSystemVersion": minimum = value
        case "item":
            inItem = false
            guard let enclosure, let urlText = enclosure["url"], let url = URL(string: urlText), url.scheme == "https"
            else { return }
            let version = enclosure["sparkle:shortVersionString"] ?? title.replacingOccurrences(of: "Version ", with: "")
            releases.append(SparkleRelease(title: title, version: version, channel: channel,
                                           minimumSystemVersion: minimum, url: url,
                                           length: enclosure["length"].flatMap { Int64($0) },
                                           edSignature: enclosure["sparkle:edSignature"],
                                           sha256: enclosure["hash"]?.lowercased()))
        default: break
        }
    }
}

/// Where Wisp's install of Proton VPN is, with the words for it.
public enum VPNInstallStep: Equatable, Sendable {
    case finding
    /// 0…1, and the size in bytes when known.
    case downloading(fraction: Double, total: Int64?)
    case checking
    case installing
    case installed
    case failed(String)

    public var title: String {
        switch self {
        case .finding: "Finding the latest Proton VPN…"
        case .downloading: "Downloading Proton VPN…"
        case .checking: "Checking Proton's signature…"
        case .installing: "Installing…"
        case .installed: "Installed. Sign in once to finish."
        case .failed(let reason): reason
        }
    }

    public var isWorking: Bool {
        switch self {
        case .installed, .failed: false
        default: true
        }
    }

    /// "48 of 125 MB"
    public var detail: String? {
        guard case .downloading(let fraction, let total?) = self, total > 0 else { return nil }
        let mb = Double(total) / 1_000_000
        return "\(Int((mb * fraction).rounded())) of \(Int(mb.rounded())) MB"
    }
}

public extension VPNProvider {
    /// Proton VPN's update feed, public key and signing team (read from its app: `SUFeedURL`, `SUPublicEDKey`, and
    /// the Developer ID team in its code signature).
    static let protonFeedURL = URL(string: "https://protonvpn.com/download/macos/updates/v5/sparkle.xml")!
    static let protonPublicEDKey = "y7wt2MmWReFFUiBA7kUO2yeATskHETavgiQe9Ib2+7g="
    static let protonTeamID = "J6S6Q257EK"
    /// What its app's code signature must satisfy before Wisp copies it into Applications.
    static var protonCodeRequirement: String {
        "anchor apple generic and identifier \"\(VPNProvider.proton.appBundleID)\" and certificate leaf[subject.OU] = \"\(protonTeamID)\""
    }
}
