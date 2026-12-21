import Foundation

/// A ready-made calm version of a big site ("YouTube without Shorts"): a list of parts to hide, applied as a boost.
/// CSS only, like every boost, so the worst a stale selector can do is hide nothing.
///
/// Why: zapping works on any site, but the sites people most want calmer are the same few, and a one-click
/// preset is the difference between "I should" and "done".
public struct BoostPreset: Identifiable, Equatable, Sendable {
    public let id: String
    /// The site it's for, without "www." (covers subdomains).
    public let site: String
    public let title: String
    public let summary: String
    public let hiddenSelectors: [String]

    /// Every preset, in the order the boost panel lists them.
    public static let all: [BoostPreset] = [
        BoostPreset(
            id: "youtube-no-shorts", site: "youtube.com", title: "No Shorts",
            summary: "Hides Shorts shelves and the Shorts button.",
            hiddenSelectors: [
                "ytd-reel-shelf-renderer", "ytd-rich-shelf-renderer[is-shorts]", "ytd-rich-section-renderer:has([is-shorts])",
                "grid-shelf-view-model", "ytd-guide-entry-renderer:has(a[title=\"Shorts\"])",
                "ytd-mini-guide-entry-renderer[aria-label=\"Shorts\"]", "yt-chip-cloud-chip-renderer:has([title=\"Shorts\"])",
            ]),
        BoostPreset(
            id: "youtube-no-recommendations", site: "youtube.com", title: "No recommendations",
            summary: "Hides the home feed, Up next and end screens. Search and subscriptions still work.",
            hiddenSelectors: [
                "ytd-browse[page-subtype=\"home\"] #contents", "#related", "ytd-watch-next-secondary-results-renderer",
                ".ytp-endscreen-content", ".ytp-ce-element", ".ytp-autonav-endscreen-countdown-overlay",
            ]),
        BoostPreset(
            id: "reddit-just-the-thread", site: "reddit.com", title: "Just the thread",
            summary: "Hides the sidebars, trending posts and related posts.",
            hiddenSelectors: [
                "#left-sidebar-container", "#right-sidebar-container", "pdp-right-rail", "reddit-pdp-right-rail-post",
                "shreddit-ad-post", "shreddit-comments-page-ad", "faceplate-tracker[source=\"trending\"]",
                "[bundlename=\"related_posts\"]",
            ]),
        BoostPreset(
            id: "x-no-sidebar", site: "x.com", title: "Just the timeline",
            summary: "Hides trends, \"Who to follow\" and other sidebar boxes.",
            hiddenSelectors: [
                "[data-testid=\"sidebarColumn\"]", "[aria-label=\"Timeline: Trending now\"]",
            ]),
        BoostPreset(
            id: "instagram-no-reels", site: "instagram.com", title: "No Reels or Explore",
            summary: "Hides the Reels and Explore buttons and suggested people.",
            hiddenSelectors: [
                "a[href=\"/reels/\"]", "a[href=\"/explore/\"]", "a[href^=\"/explore/people/\"]",
            ]),
        BoostPreset(
            id: "facebook-no-reels", site: "facebook.com", title: "No Reels or Stories",
            summary: "Hides Reels and Stories in the feed.",
            hiddenSelectors: [
                "[aria-label=\"Stories\"]", "[aria-label=\"Reels\"]", "div:has(> [aria-label=\"Reels\"])",
            ]),
        BoostPreset(
            id: "linkedin-no-feed", site: "linkedin.com", title: "No feed",
            summary: "Hides the home feed and news. Messages, jobs and profiles still work.",
            hiddenSelectors: [
                ".scaffold-finite-scroll", "#feed-news-module", ".feed-follows-module",
            ]),
    ]

    /// The presets for `url`'s site.
    public static func presets(for url: URL) -> [BoostPreset] {
        all.filter { FocusBlocklist.isBlocked(url, sites: [$0.site]) }
    }

    /// The presets for a boost's site key ("m.youtube.com" → YouTube's).
    public static func presets(forSite site: String) -> [BoostPreset] {
        guard let url = URL(string: "https://\(site)/") else { return [] }
        return presets(for: url)
    }

    /// Whether every part this preset hides is in `boost`.
    public func isApplied(in boost: Boost) -> Bool {
        let hidden = Set(boost.hiddenSelectors)
        return hiddenSelectors.allSatisfy(hidden.contains)
    }

    /// Adds the preset's parts to `boost` (keeping what was zapped by hand) and turns the boost on.
    public func apply(to boost: inout Boost) {
        for selector in hiddenSelectors where !boost.hiddenSelectors.contains(selector) {
            boost.hiddenSelectors.append(selector)
        }
        boost.isEnabled = true
        boost.modified = .now
    }

    /// Takes the preset's parts back out (other presets' and hand-zapped parts stay).
    public func remove(from boost: inout Boost, keeping others: [BoostPreset] = []) {
        let kept = Set(others.filter { $0.id != id && $0.isApplied(in: boost) }.flatMap(\.hiddenSelectors))
        let mine = Set(hiddenSelectors).subtracting(kept)
        boost.hiddenSelectors.removeAll { mine.contains($0) }
        boost.modified = .now
    }
}
