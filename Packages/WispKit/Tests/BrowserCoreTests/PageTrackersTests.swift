import Foundation
import Testing
@testable import BrowserCore

@Suite("Who's tracking this page")
struct PageTrackersTests {
    private func url(_ string: String) -> URL { URL(string: string)! }

    @Test func groupsSitesByCompany() {
        var trackers = PageTrackers()
        for address in ["https://securepubads.g.doubleclick.net/a", "https://stats.g.doubleclick.net/b",
                        "https://www.google-analytics.com/g/collect", "https://connect.facebook.net/en_US/fbevents.js",
                        "https://static.criteo.net/js/ld.js"] {
            trackers.record(url(address))
        }
        let companies = trackers.companies()
        #expect(companies.map(\.name) == ["Google", "Criteo", "Meta"])
        let google = companies[0]
        #expect(google.count == 3)
        #expect(google.sites == ["doubleclick.net", "google-analytics.com"])
        #expect(google.kinds == [.ads, .analytics])
        #expect(google.detail == "Ads, Analytics")
        #expect(google.isKnownCompany)
        #expect(companies[2].detail == "Social")
    }

    @Test func unknownSitesKeepTheirName() {
        var trackers = PageTrackers()
        trackers.record(url("https://pixel.tinytracker.example/p.gif"))
        trackers.record(url("https://metrics.news.co.uk/hit"))
        let companies = trackers.companies(pageSite: "news.co.uk")
        #expect(Set(companies.map(\.name)) == ["tinytracker.example", "news.co.uk"])
        let own = companies.first { $0.name == "news.co.uk" }!
        #expect(own.isThisSite)
        #expect(own.detail == "This site")
        let other = companies.first { $0.name == "tinytracker.example" }!
        #expect(!other.isKnownCompany)
        #expect(other.detail == "Ad or tracker")
    }

    @Test func staysSmallAndIgnoresHostlessURLs() {
        var trackers = PageTrackers()
        trackers.record(url("about:blank"))
        #expect(trackers.isEmpty)
        for index in 0..<(PageTrackers.maxSites + 20) { trackers.record(url("https://t\(index).example\(index).com/x")) }
        #expect(trackers.sites.count == PageTrackers.maxSites)
        // Sites already listed keep counting.
        trackers.record(url("https://t0.example0.com/y"))
        #expect(trackers.sites["example0.com"] == 2)
    }

    @Test func cookieBannersAreNamedAsSuch() {
        var trackers = PageTrackers()
        trackers.record(url("https://cdn.cookielaw.org/consent/x.js"))
        trackers.record(url("https://geolocation.onetrust.io/cookieconsentpub/v1/geo/location"))
        let companies = trackers.companies()
        #expect(companies.map(\.name) == ["OneTrust"])
        #expect(companies.first?.detail == "Cookie banner")
    }

    @Test func ordersTiesByName() {
        var trackers = PageTrackers()
        trackers.record(url("https://www.hotjar.com/a"))
        trackers.record(url("https://script.crazyegg.com/b"))
        #expect(trackers.companies().map(\.name) == ["crazyegg.com", "Hotjar"])
    }

    @Test func everyTableSiteIsARegistrableSite() {
        // The table is looked up by registrable site, so a subdomain key would never match.
        #expect(TrackerCompanies.table.count > 100)
        for site in TrackerCompanies.table.keys {
            #expect(LoginSite.site(forHost: site) == site)
            #expect(LoginSite.site(forHost: "sub.\(site)") == site)
        }
    }
}
