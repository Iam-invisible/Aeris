import Foundation

/// The sites Shields blocked on the page in a tab, for "Who's tracking this page" in the Shields panel. Kept in
/// memory with the tab and cleared when a new page starts; never saved, so it tells nothing about past pages.
public struct PageTrackers: Equatable, Sendable {
    /// Blocked requests per registrable site ("doubleclick.net").
    public private(set) var sites: [String: Int] = [:]

    /// A page that blocks from hundreds of one-off hosts still keeps this small.
    static let maxSites = 200

    public init() {}

    public var isEmpty: Bool { sites.isEmpty }

    /// Counts one blocked request. Cheap: called for every request Shields blocks.
    public mutating func record(_ url: URL) {
        guard let host = url.host(), !host.isEmpty else { return }
        let site = LoginSite.site(forHost: host)
        if sites[site] == nil, sites.count >= Self.maxSites { return }
        sites[site, default: 0] += 1
    }

    /// The blocked sites grouped by the company behind them, most blocked first. Sites with no known owner are
    /// listed by their own name; the page's own site (`pageSite`) is marked as such.
    public func companies(pageSite: String? = nil) -> [TrackerSummary] {
        var byName: [String: TrackerSummary] = [:]
        for (site, count) in sites {
            let owner = TrackerCompanies.owner(ofSite: site)
            let name = owner?.company ?? site
            var summary = byName[name] ?? TrackerSummary(name: name, isKnownCompany: owner != nil,
                                                         isThisSite: owner == nil && site == pageSite)
            summary.count += count
            summary.sites.append(site)
            if let kind = owner?.kind, !summary.kinds.contains(kind) { summary.kinds.append(kind) }
            byName[name] = summary
        }
        return byName.values.map { summary in
            var summary = summary
            summary.sites.sort()
            summary.kinds.sort()
            return summary
        }
        .sorted { $0.count != $1.count ? $0.count > $1.count : $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// One company (or unknown site) in "Who's tracking this page".
public struct TrackerSummary: Equatable, Sendable, Identifiable {
    public var id: String { name }
    public let name: String
    /// What its blocked sites do, in a fixed order (ads before analytics…). Empty for an unknown site.
    public var kinds: [TrackerKind] = []
    /// Its registrable sites that were blocked, sorted.
    public var sites: [String] = []
    public var count = 0
    /// A company from `TrackerCompanies`, not just a site name.
    public let isKnownCompany: Bool
    /// An unknown site that is the page's own: the site tracking itself.
    public let isThisSite: Bool

    /// The line under the name: "Ads, Analytics" or, for an unknown site, a plain description.
    public var detail: String {
        if isThisSite { return "This site" }
        if kinds.isEmpty { return sites.count == 1 ? "Ad or tracker" : sites.joined(separator: ", ") }
        return kinds.map(\.displayName).joined(separator: ", ")
    }
}
