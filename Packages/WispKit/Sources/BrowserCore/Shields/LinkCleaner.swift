import Foundation

/// Removes tracking parameters (click IDs, `utm_` campaign tags) from links before they're opened, so sites
/// and ad networks can't follow you from page to page with them. Only parameters that exist purely for
/// tracking are removed; anything a page might need to work stays.
public enum LinkCleaner {
    /// Removed on every site.
    static let globalParameters: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "mc_cid", "mc_eid", "yclid", "ysclid",
        "igshid", "twclid", "ttclid", "li_fat_id", "_hsenc", "_hsmi", "__hssc", "__hstc", "__hsfp", "hsctatracking",
        "mkt_tok", "oly_anon_id", "oly_enc_id", "vero_conv", "vero_id", "wickedid", "_openstat", "rb_clickid",
        "s_cid", "ml_subscriber", "ml_subscriber_hash", "epik", "srsltid",
    ]
    static let globalPrefixes = ["utm_"]
    /// Removed only on these sites, where the name is a share/tracking ID (elsewhere it may mean something).
    static let siteParameters: [String: Set<String>] = [
        "youtube.com": ["si", "pp", "feature"],
        "youtu.be": ["si", "feature"],
        "open.spotify.com": ["si"],
        "instagram.com": ["igsh"],
        "x.com": ["s", "t"],
        "twitter.com": ["s", "t"],
        "amazon.com": ["pd_rd_r", "pd_rd_w", "pd_rd_wg", "pf_rd_p", "pf_rd_r", "pd_rd_i"],
    ]

    /// The URL without tracking parameters, or nil if there was nothing to remove.
    public static func clean(_ url: URL) -> URL? {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.percentEncodedQueryItems, !items.isEmpty else { return nil }
        let site = siteParameters.first { ShieldsSite.matches(url, anyOf: [$0.key]) }?.value ?? []
        let kept = items.filter { item in
            let name = (item.name.removingPercentEncoding ?? item.name).lowercased()
            if globalParameters.contains(name) || site.contains(name) { return false }
            return !globalPrefixes.contains { name.hasPrefix($0) }
        }
        guard kept.count != items.count else { return nil }
        // Percent-encoded items keep the rest of the query byte-for-byte (e.g. "%2B" stays a plus sign).
        components.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return components.url
    }
}
