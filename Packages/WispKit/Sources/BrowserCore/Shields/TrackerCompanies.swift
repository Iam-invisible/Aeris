import Foundation

/// What a tracker is there for, in words people know.
public enum TrackerKind: String, CaseIterable, Sendable, Comparable {
    case ads, analytics, social, recording, profiles
    /// A cookie pop-up's consent tool, blocked by the cookie-banner filters rather than for tracking.
    case consent

    public var displayName: String {
        switch self {
        case .ads: "Ads"
        case .analytics: "Analytics"
        case .social: "Social"
        case .recording: "Session recording"
        case .profiles: "Ad profiles"
        case .consent: "Cookie banner"
        }
    }

    public static func < (a: TrackerKind, b: TrackerKind) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }
}

/// Who owns the tracking sites Shields blocks most, so "Who's tracking this page" can say "Google" instead of
/// "doubleclick.net". Written by hand from public ownership facts rather than bundling a tracker list, whose
/// licenses don't allow every use (see DECISIONS.md "Who's tracking this page"). Sites not here are shown by
/// their own name. Keys are registrable sites (`LoginSite.site(forHost:)`).
public enum TrackerCompanies {
    public struct Owner: Equatable, Sendable {
        public let company: String
        public let kind: TrackerKind
    }

    /// The company behind `site` and what that site does for it, if known.
    public static func owner(ofSite site: String) -> Owner? {
        table[site]
    }

    static let table: [String: Owner] = {
        var table: [String: Owner] = [:]
        for (company, entries) in companies {
            for (kind, sites) in entries {
                for site in sites { table[site] = Owner(company: company, kind: kind) }
            }
        }
        return table
    }()

    private static let companies: [(String, [(TrackerKind, [String])])] = [
        ("Google", [(.ads, ["doubleclick.net", "googlesyndication.com", "googleadservices.com", "googletagservices.com",
                            "2mdn.net", "admob.com", "google.com", "googleapis.com"]),
                    (.analytics, ["google-analytics.com", "googletagmanager.com", "app-measurement.com",
                                  "googleoptimize.com"]),
                    (.social, ["youtube.com", "youtube-nocookie.com"])]),
        ("Meta", [(.social, ["facebook.net", "facebook.com", "fbcdn.net", "instagram.com"]), (.ads, ["atdmt.com"])]),
        ("Amazon", [(.ads, ["amazon-adsystem.com", "assoc-amazon.com", "media-amazon.com"])]),
        ("Microsoft", [(.ads, ["bing.com", "adnxs.com", "adnxs-simple.com"]), (.recording, ["clarity.ms"]),
                       (.social, ["linkedin.com", "licdn.com"])]),
        ("X", [(.social, ["twitter.com", "x.com", "twimg.com", "t.co"]), (.ads, ["ads-twitter.com"])]),
        ("TikTok", [(.social, ["tiktok.com", "tiktokcdn.com", "byteoversea.com"])]),
        ("Snap", [(.social, ["snapchat.com", "sc-static.net"])]),
        ("Pinterest", [(.social, ["pinterest.com", "pinimg.com"])]),
        ("Reddit", [(.social, ["reddit.com", "redditstatic.com", "redditmedia.com"])]),
        ("Adobe", [(.analytics, ["omtrdc.net", "2o7.net", "adobedtm.com"]), (.profiles, ["demdex.net"]),
                   (.ads, ["everesttech.net"])]),
        ("Oracle", [(.profiles, ["bluekai.com", "bkrtx.com"]), (.analytics, ["moatads.com"]), (.social, ["addthis.com"])]),
        ("Yahoo", [(.ads, ["yahoo.com", "advertising.com", "adtechus.com"])]),
        ("Yandex", [(.analytics, ["yandex.ru", "yandex.com"])]),
        ("Baidu", [(.analytics, ["baidu.com"])]),
        ("Criteo", [(.ads, ["criteo.com", "criteo.net"])]),
        ("Taboola", [(.ads, ["taboola.com"])]),
        ("Outbrain", [(.ads, ["outbrain.com"])]),
        ("The Trade Desk", [(.ads, ["adsrvr.org"])]),
        ("PubMatic", [(.ads, ["pubmatic.com"])]),
        ("Magnite", [(.ads, ["rubiconproject.com"])]),
        ("OpenX", [(.ads, ["openx.net"])]),
        ("Index Exchange", [(.ads, ["casalemedia.com", "indexww.com"])]),
        ("Media.net", [(.ads, ["media.net"])]),
        ("Sovrn", [(.ads, ["lijit.com"])]),
        ("Teads", [(.ads, ["teads.tv"])]),
        ("TripleLift", [(.ads, ["3lift.com"])]),
        ("Sharethrough", [(.ads, ["sharethrough.com"])]),
        ("GumGum", [(.ads, ["gumgum.com"])]),
        ("33Across", [(.ads, ["33across.com"])]),
        ("Equativ", [(.ads, ["smartadserver.com"])]),
        ("Bidswitch", [(.ads, ["bidswitch.net"])]),
        ("Integral Ad Science", [(.ads, ["adsafeprotected.com"])]),
        ("DoubleVerify", [(.ads, ["doubleverify.com"])]),
        ("LiveRamp", [(.profiles, ["rlcdn.com"])]),
        ("Lotame", [(.profiles, ["crwdcntrl.net"])]),
        ("ID5", [(.profiles, ["id5-sync.com"])]),
        ("Quantcast", [(.profiles, ["quantserve.com", "quantcount.com"])]),
        ("Comscore", [(.analytics, ["scorecardresearch.com"])]),
        ("Nielsen", [(.analytics, ["imrworldwide.com"])]),
        ("Chartbeat", [(.analytics, ["chartbeat.com", "chartbeat.net"])]),
        ("Parse.ly", [(.analytics, ["parsely.com"])]),
        ("Hotjar", [(.recording, ["hotjar.com", "hotjar.io"])]),
        ("FullStory", [(.recording, ["fullstory.com"])]),
        ("Mixpanel", [(.analytics, ["mixpanel.com"])]),
        ("Segment", [(.analytics, ["segment.com", "segment.io"])]),
        ("Amplitude", [(.analytics, ["amplitude.com"])]),
        ("Heap", [(.analytics, ["heapanalytics.com"])]),
        ("New Relic", [(.analytics, ["nr-data.net", "newrelic.com"])]),
        ("Datadog", [(.analytics, ["datadoghq.com", "datadoghq-browser-agent.com"])]),
        ("Cloudflare", [(.analytics, ["cloudflareinsights.com"])]),
        ("HubSpot", [(.analytics, ["hubspot.com", "hs-analytics.net", "hs-scripts.com", "hsadspixel.net"])]),
        ("Optimizely", [(.analytics, ["optimizely.com"])]),
        ("AppsFlyer", [(.analytics, ["appsflyer.com"])]),
        ("Adjust", [(.analytics, ["adjust.com"])]),
        ("Branch", [(.analytics, ["branch.io", "app.link"])]),
        ("ShareThis", [(.social, ["sharethis.com"])]),
        ("AddToAny", [(.social, ["addtoany.com"])]),
        ("Disqus", [(.social, ["disqus.com", "disquscdn.com"])]),
        ("MediaMelon", [(.analytics, ["mediamelon.com"])]),
        ("Brightline", [(.ads, ["brightline.tv"])]),
        ("OneTrust", [(.consent, ["onetrust.com", "onetrust.io", "cookielaw.org"])]),
        ("Cookiebot", [(.consent, ["cookiebot.com"])]),
        ("Usercentrics", [(.consent, ["usercentrics.eu"])]),
        ("Didomi", [(.consent, ["didomi.io"])]),
        ("TrustArc", [(.consent, ["trustarc.com"])]),
        ("Sourcepoint", [(.consent, ["privacy-mgmt.com"])]),
    ]
}
