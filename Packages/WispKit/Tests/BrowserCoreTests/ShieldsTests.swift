import Foundation
import Testing
@testable import BrowserCore

private func rules(_ line: String) -> [(ContentBlockerRule, NetworkRole)] {
    guard case .filters(let filters) = FilterRuleParser.parse(Substring(line)) else { return [] }
    return filters.compactMap { if case .network(let rule, let role) = $0 { (rule, role) } else { nil } }
}

private func skipReason(_ line: String) -> FilterSkipReason? {
    if case .skipped(let reason) = FilterRuleParser.parse(Substring(line)) { reason } else { nil }
}

@Suite("Filter conversion")
struct FilterConversionTests {
    @Test func patternsBecomeWebKitRegexes() {
        #expect(FilterRuleParser.urlFilter(from: "||example.com^") == #"^[^:]+://+([^:/]+\.)?example\.com[/:]"#)
        #expect(FilterRuleParser.urlFilter(from: "/ads/*banner") == "/ads/.*banner")
        #expect(FilterRuleParser.urlFilter(from: "|https://x.com/a|") == #"^https://x\.com/a$"#)
        #expect(FilterRuleParser.urlFilter(from: "/ads^") == "/ads([^a-zA-Z0-9_.%-].*)?$")
        #expect(FilterRuleParser.urlFilter(from: "/a^b") == "/a[^a-zA-Z0-9_.%-]b")
        #expect(FilterRuleParser.urlFilter(from: "/metrics^|") == "/metrics[^a-zA-Z0-9_.%-]?$")
        #expect(FilterRuleParser.urlFilter(from: "||ads.example^|") == #"^[^:]+://+([^:/]+\.)?ads\.example[/:]$"#)
        #expect(FilterRuleParser.urlFilter(from: "*ad.js*") == #"ad\.js"#)
        // WebKit has no "|" alternation.
        #expect(FilterRuleParser.urlFilter(from: "a|b") == nil)
    }

    @Test func requestOptions() throws {
        let parsed = rules("||ads.com^$script,third-party,domain=a.com|~b.a.com")
        #expect(parsed.count == 2)
        let (block, role) = try #require(parsed.first)
        #expect(role == .block)
        #expect(block.action == .block)
        #expect(block.resourceTypes == ["script"])
        #expect(block.loadType == .thirdParty)
        #expect(block.ifDomain == ["*a.com"])
        // WebKit can't mix if-domain and unless-domain, so the exclusion becomes an exception.
        #expect(parsed[1].1 == .exception)
        #expect(parsed[1].0.ifDomain == ["*b.a.com"])

        let frames = rules("||ads.com^$image,subdocument")
        #expect(frames.map(\.0.resourceTypes) == [["image"], ["document"]])
        #expect(frames[1].0.loadContext == [.childFrame])

        let inverted = try #require(rules("||cdn.com/x$~script,~subdocument").first?.0)
        #expect(!inverted.resourceTypes.contains("script"))
        #expect(inverted.resourceTypes.contains("image"))

        let exception = try #require(rules("@@||site.com/ok.js$script").first)
        #expect(exception.1 == .exception)
        #expect(exception.0.action == .ignorePreviousRules)

        let page = try #require(rules("@@||site.com^$document").first)
        #expect(page.1 == .allowPage)
        #expect(page.0.urlFilter == ".*")
        #expect(page.0.ifDomain == ["*site.com"])
        #expect(rules("@@||site.com^$generichide").first?.1 == .allowGenericHide)
    }

    @Test func unsupportedFiltersAreSkipped() {
        #expect(skipReason("||ads.com^$csp=script-src 'none'") == .unsupportedOption)
        #expect(skipReason("/banner[0-9]+/") == .regex)
        #expect(skipReason("example.com##+js(trusted-set-cookie, x, 1)") == .scriptInjection)
        #expect(skipReason("##+js(set, x, 1)") == .tooBroad)
        #expect(skipReason("example.com#$#body { color: red }") == .scriptInjection)
        #expect(skipReason("##.ad:has-text(Sponsored)") == .extendedCSS)
        #expect(skipReason("google.*##.ad") == .invalidDomain)
        #expect(skipReason("||ads.com^$document") == .documentBlock)
        #expect(skipReason("*") == .tooBroad)
        #expect(skipReason("||пример.рф^") == .nonASCII)
        #expect(FilterRuleParser.parse("! comment") == .ignored)
        #expect(FilterRuleParser.parse("[Adblock Plus 2.0]") == .ignored)
    }

    @Test func cosmeticFilters() {
        guard case .filters(let filters) = FilterRuleParser.parse("a.com,~b.a.com#?#div:-abp-has(> .ad)"),
              case .cosmetic(let cosmetic) = filters.first else { Issue.record("not cosmetic"); return }
        #expect(cosmetic.selector == "div:has(> .ad)")
        #expect(cosmetic.include == ["*a.com"])
        #expect(cosmetic.exclude == ["*b.a.com"])
        #expect(!cosmetic.isException)
        // A "#" inside a URL filter doesn't make it cosmetic.
        guard case .filters(let network) = FilterRuleParser.parse("||example.com/#ad"),
              case .network = network.first else { Issue.record("should be a request filter"); return }
    }

    @Test func builderMergesExceptionsAndLaysOutLists() throws {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: """
        [Adblock Plus 2.0]
        ! Title: test
        ##.ad
        example.com#@#.ad
        ##.gone
        #@#.gone
        ##[data-ad-slot]
        shop.com##.promo
        ||tracker.com^
        @@||tracker.com/ok.js
        @@||safe.com^$document
        !#if !env_safari
        ||chrome-only.com^
        !#endif
        """)
        let build = builder.build()
        #expect(build.documents.map(\.name) == ["hide-generic-0", "hide-site-0", "network-0"])
        #expect(build.stats.skipped.isEmpty)

        // Only selectors without a leading class/id stay in WebKit's every-page list.
        let generic = try parse(build.documents[0].json)
        #expect(generic.count == 2) // "[data-ad-slot]" + the page exception
        #expect(selector(generic[0]) == "[data-ad-slot]")

        // Site hiding is anchored to the page's address, not ".*" + if-domain (that costs every page load).
        let site = try parse(build.documents[1].json)
        #expect(trigger(site[0])["url-filter"] as? String == #"^[^:]+://+([^:/]+\.)?shop\.com[/:]"#)
        #expect(trigger(site[0])["resource-type"] as? [String] == ["document"])
        #expect(trigger(site[0])["if-domain"] == nil)
        #expect(selector(site[0]) == ".promo")

        let network = try parse(build.documents[2].json)
        #expect(network.count == 4) // block, exception, page exception, keep-top-document
        #expect(!build.documents[2].json.contains("chrome-only"))
        let last = try #require(network.last)
        #expect(trigger(last)["resource-type"] as? [String] == ["document"])
        #expect(trigger(last)["load-context"] as? [String] == ["top-frame"])

        // The rest of generic hiding is looked up per page.
        let index = build.genericHiding
        #expect(index.css(for: [".ad", ".content"], on: URL(string: "https://news.com/")) == ".ad{display:none!important}\n")
        #expect(index.css(for: [".ad"], on: URL(string: "https://www.example.com/")) == "")
        #expect(index.css(for: [".gone"], on: URL(string: "https://news.com/")) == "")
        #expect(index.css(for: [".ad"], on: URL(string: "https://safe.com/")) == "")
    }

    @Test func genericHidingKeys() {
        #expect(GenericHidingIndex.key(for: "#banner > a") == "#banner")
        #expect(GenericHidingIndex.key(for: ".ad.wide") == ".ad")
        #expect(GenericHidingIndex.key(for: ".ad-slot_2:not(.x)") == ".ad-slot_2")
        #expect(GenericHidingIndex.key(for: "[data-ad]") == nil)
        #expect(GenericHidingIndex.key(for: #"#\5f cookie"#) == nil)
        #expect(GenericHidingIndex.key(for: #"#ad\:x"#) == nil)
        #expect(GenericHidingIndex.key(for: "#") == nil)
    }

    @Test func siteHidingMatchesThePageAddress() throws {
        let filter = try #require(ContentBlockerListBuilder.siteDocumentFilter("*shop.com"))
        let regex = try NSRegularExpression(pattern: filter, options: [.caseInsensitive])
        func matches(_ url: String) -> Bool {
            regex.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)) != nil
        }
        #expect(matches("https://shop.com/"))
        #expect(matches("https://www.shop.com/cart?x=1"))
        #expect(matches("http://shop.com:8080/"))
        #expect(!matches("https://notshop.com/"))
        #expect(!matches("https://shop.com.evil.net/"))
        #expect(!matches("https://evil.net/?u=https://shop.com/"))
        #expect(ContentBlockerListBuilder.siteDocumentFilter("shop.com") == #"^[^:]+://+shop\.com[/:]"#)
        #expect(ContentBlockerListBuilder.siteDocumentFilter("*") == nil)
        #expect(ContentBlockerListBuilder.siteDocumentFilter("*bad domain.com") == nil)
    }

    @Test func siteHidingIsOneRulePerSiteAndKeepsExceptions() throws {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: """
        a.com,b.com##.promo
        b.com#@#.promo
        c.com##.promo
        @@||d.com^$elemhide
        d.com##.box
        """)
        let site = try parse(try #require(builder.build().documents.first { $0.name == "hide-site-0" }).json)
        let hiding = site.filter { action($0)["type"] as? String == "css-display-none" }
        #expect(hiding.compactMap { trigger($0)["url-filter"] as? String } == [
            #"^[^:]+://+([^:/]+\.)?a\.com[/:]"#, #"^[^:]+://+([^:/]+\.)?c\.com[/:]"#, #"^[^:]+://+([^:/]+\.)?d\.com[/:]"#,
        ])
        // The elemhide exception still follows the rules it cancels.
        let last = try #require(site.last)
        #expect(action(last)["type"] as? String == "ignore-previous-rules")
        #expect(trigger(last)["if-domain"] as? [String] == ["*d.com"])
    }

    @Test func largeListsSplitAndRepeatTheirExceptions() {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: (0..<10).map { "||ads\($0).com^" }.joined(separator: "\n") + "\n@@||ads1.com/ok")
        let documents = builder.build(maxRulesPerList: 5).documents
        #expect(documents.map(\.name) == ["network-0", "network-1", "network-2", "network-3"])
        for document in documents { #expect(document.json.contains("ok")) }
        #expect(documents.allSatisfy { $0.ruleCount <= 5 })
    }

    @Test func jsonIsEscaped() throws {
        var rule = ContentBlockerRule(urlFilter: #"a\"b"#, action: .cssDisplayNone, selector: #"a[href="x\y"]"#)
        rule.ifDomain = ["*a.com"]
        let parsed = try parse([rule].contentBlockerJSON())
        #expect(selector(parsed[0]) == #"a[href="x\y"]"#)
        #expect(trigger(parsed[0])["url-filter"] as? String == #"a\"b"#)
    }

    private func parse(_ json: String) throws -> [[String: Any]] {
        try #require(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
    }
    private func trigger(_ rule: [String: Any]) -> [String: Any] { rule["trigger"] as? [String: Any] ?? [:] }
    private func action(_ rule: [String: Any]) -> [String: Any] { rule["action"] as? [String: Any] ?? [:] }
    private func selector(_ rule: [String: Any]) -> String? { (rule["action"] as? [String: Any])?["selector"] as? String }
}

@Suite("Link cleaning and Shields settings")
struct LinkCleanerTests {
    @Test func removesTrackingParameters() {
        let url = URL(string: "https://shop.com/item?id=7&utm_source=news&fbclid=abc&q=a%2Bb")!
        #expect(LinkCleaner.clean(url)?.absoluteString == "https://shop.com/item?id=7&q=a%2Bb")
        #expect(LinkCleaner.clean(URL(string: "https://a.com/?gclid=1")!)?.absoluteString == "https://a.com/")
        #expect(LinkCleaner.clean(URL(string: "https://a.com/?id=1")!) == nil)
        #expect(LinkCleaner.clean(URL(string: "https://a.com/")!) == nil)
        // Site-specific share IDs only go where they're tracking.
        #expect(LinkCleaner.clean(URL(string: "https://www.youtube.com/watch?v=x&si=abc")!)?.absoluteString
            == "https://www.youtube.com/watch?v=x")
        #expect(LinkCleaner.clean(URL(string: "https://example.com/?si=abc")!) == nil)
        #expect(LinkCleaner.clean(URL(string: "ftp://a.com/?utm_source=x")!) == nil)
    }

    @Test func sitesCoverSubdomains() {
        let off: Set<String> = ["example.com"]
        #expect(ShieldsSite.key(for: URL(string: "https://www.Example.com/a")) == "example.com")
        #expect(ShieldsSite.matches(URL(string: "https://news.example.com/"), anyOf: off))
        #expect(ShieldsSite.matches(URL(string: "https://www.example.com/"), anyOf: off))
        #expect(!ShieldsSite.matches(URL(string: "https://notexample.com/"), anyOf: off))
        #expect(!ShieldsSite.matches(URL(string: "https://example.org/"), anyOf: off))
    }

    @Test func wantedGroupsFollowSettings() {
        var settings = BrowserSettings()
        #expect(Set(FilterListCatalog.wantedGroups(settings).keys) == [.blocking, .cookieBanners])
        settings.hideCookieBanners = false
        #expect(Set(FilterListCatalog.wantedGroups(settings).keys) == [.blocking])
        // Standard takes only YouTube's scriptlets from uBlock Origin's lists.
        let standard = FilterListCatalog.wantedGroups(settings)[.blocking] ?? []
        #expect(standard.filter { $0.onlySites != nil }.map(\.id) == ["ubo-filters", "ubo-quick-fixes"])
        #expect(standard.filter { $0.onlySites != nil }.allSatisfy { $0.isTrusted && $0.onlySites == FilterListCatalog.youTubeSites })
        #expect(!standard.contains(FilterListCatalog.ublockFilters))
        #expect(standard.first { $0.id == "easylist" }?.isTrusted == false)
        settings.shieldsLevel = .strict
        #expect(FilterListCatalog.wantedGroups(settings)[.blocking]?.contains(FilterListCatalog.ublockFilters) == true)
        #expect(FilterListCatalog.wantedGroups(settings)[.blocking]?.contains(FilterListCatalog.ublockQuickFixes) == true)
        settings.shieldsLevel = .off
        #expect(FilterListCatalog.wantedGroups(settings).isEmpty)
    }

    @Test func includesAreFoundAndPutInPlace() throws {
        let text = """
        ! Title: uBlock filters
        a.com##.ad
        !#include filters-2020.txt
        !#include ../secret.txt
        !#include https://evil.example/x.txt
        !#include filters-2020.txt
        !#if env_mobile
        !#include filters-mobile.txt
        !#endif
        !#if env_safari
        !#include safari.txt
        !#endif
        """
        #expect(FilterListIncludes.names(in: text) == ["filters-2020.txt", "safari.txt"])
        #expect(FilterListIncludes.names(in: "a.com##.ad") == [])
        #expect(!FilterListIncludes.isValidName("x.js"))
        #expect(!FilterListIncludes.isValidName(".hidden.txt"))

        let expanded = FilterListIncludes.expand(text) { $0 == "filters-2020.txt" ? "b.com##.ad\nc.com##.ad" : nil }
        #expect(expanded.contains("a.com##.ad\nb.com##.ad\nc.com##.ad\n!#include ../secret.txt"))
        #expect(expanded.contains("!#if env_mobile\n!#include filters-mobile.txt\n!#endif"))

        let child = try #require(FilterListCatalog.ublockFilters.included("filters-2020.txt"))
        #expect(child.id == "ubo-filters+filters-2020")
        #expect(child.url.absoluteString == "https://ublockorigin.github.io/uAssets/filters/filters-2020.txt")
        #expect(child.isTrusted)
        #expect(FilterListCatalog.ublockFilters.included("../x.txt") == nil)
        #expect(FilterListCatalog.ublockFilters.followsIncludes)
        #expect(!FilterListCatalog.easyListCookie.followsIncludes)
        #expect(!FilterListCatalog.ublockFilters.limited(to: ["youtube.com"]).followsIncludes)
    }

    @Test func compiledStateKnowsWhatIsDue() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let wanted: [ShieldsGroup: [FilterListSource]] = [.blocking: [FilterListCatalog.easyList]]
        var state = ShieldsCompiledState()
        #expect(state.groupsNeedingUpdate(wanted, now: now) == [.blocking])

        state.groups["blocking"] = .init(sourceIDs: ["easylist"], identifiers: ["blocking.network-0"], ruleCount: 10,
                                         compiled: now)
        state.sources["easylist"] = .init(etag: nil, lastModified: nil, fetched: now, lineCount: 100)
        #expect(state.groupsNeedingUpdate(wanted, now: now.addingTimeInterval(3600)).isEmpty)
        #expect(state.groupsNeedingUpdate(wanted, now: now.addingTimeInterval(5 * 24 * 3600)) == [.blocking])
        #expect(state.identifiers(for: wanted) == ["blocking.network-0"])

        // Different lists (e.g. switching to Strict) or a newer converter mean a rebuild.
        let strict: [ShieldsGroup: [FilterListSource]] = [.blocking: [FilterListCatalog.easyList, FilterListCatalog.ublockFilters]]
        #expect(state.groupsNeedingUpdate(strict, now: now) == [.blocking])
        state.converterVersion = 0
        #expect(state.groupsNeedingUpdate(wanted, now: now) == [.blocking])
    }

    @Test func settingsDecodeWithoutShieldsKeys() throws {
        let old = try JSONDecoder().decode(BrowserSettings.self, from: Data(#"{"layout":"compactTop"}"#.utf8))
        #expect(old.shieldsLevel == .standard)
        #expect(old.hideCookieBanners)
        #expect(old.cleanLinks)
        #expect(old.shieldsOffSites.isEmpty)
    }
}
