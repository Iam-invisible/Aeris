import Foundation

/// Turns the page styles and filter that are on into one stylesheet per site, for the mods' page script.
///
/// Why grouped by site: the script carries every sheet to every page, and the page picks the ones for its host.
/// Grouping keeps that payload small and the matching to one loop.
public enum ModStylesheets {
    /// The key for CSS that goes on every site.
    public static let everySite = "*"

    /// Site (without "www.", or `everySite`) → CSS. Empty when no page mod is on.
    public static func sheets(for mods: [Mod]) -> [String: String] {
        var sheets: [String: String] = [:]
        for mod in mods {
            guard let css = mod.css?.trimmingCharacters(in: .whitespacesAndNewlines), !css.isEmpty else { continue }
            let sites = mod.sites.isEmpty ? [everySite] : mod.sites
            for site in sites {
                let key = site == everySite ? site : normalized(site)
                sheets[key] = sheets[key].map { $0 + "\n" + css } ?? css
            }
        }
        return sheets
    }

    /// The CSS a page on `host` gets: every-site sheets first, then each site sheet whose site covers the host.
    public static func css(forHost host: String, in sheets: [String: String]) -> String {
        let host = normalized(host)
        var parts: [String] = []
        if let all = sheets[everySite] { parts.append(all) }
        for site in sheets.keys.sorted() where site != everySite && (host == site || host.hasSuffix("." + site)) {
            parts.append(sheets[site]!)
        }
        return parts.joined(separator: "\n")
    }

    static func normalized(_ host: String) -> String {
        let host = host.lowercased()
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}
