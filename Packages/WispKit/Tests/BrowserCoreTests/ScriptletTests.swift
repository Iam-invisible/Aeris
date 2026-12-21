import Foundation
import Testing
@testable import BrowserCore

private func scriptlet(_ line: String) -> ScriptletFilter? {
    guard case .filters(let filters) = FilterRuleParser.parse(Substring(line)),
          case .scriptlet(let filter) = filters.first else { return nil }
    return filter
}

@Suite("Scriptlets")
struct ScriptletTests {
    @Test func parsesCallsAndAliases() throws {
        let filter = try #require(scriptlet("example.com,~shop.example.com,google.*##+js(set, ads.blocked, false)"))
        #expect(filter.call == ScriptletCall(name: "set-constant", args: ["ads.blocked", "false"]))
        #expect(filter.include == ["example.com", "google.*"])
        #expect(filter.exclude == ["shop.example.com"])
        #expect(!filter.isException)

        #expect(ScriptletCall.parse(#"aopr.js, a\,b, "quoted, text", /re\.x/"#)
            == ScriptletCall(name: "abort-on-property-read", args: ["a,b", "quoted, text", #"/re\.x/"#]))
        #expect(scriptlet("a.com#@#+js()")?.call == nil)
        #expect(scriptlet("a.com#@#+js(nostif, ad)")?.isException == true)
    }

    @Test func everyAliasPointsAtASupportedScriptlet() {
        for (alias, name) in ScriptletCall.aliases {
            #expect(ScriptletCall.supportedNames.contains(name), "\(alias) → \(name)")
        }
    }

    @Test func looksUpBySiteWithExceptions() {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: """
        example.com##+js(set, a, 1)
        example.com,~shop.example.com##+js(nostif, ad)
        news.example.com#@#+js(set, a, 1)
        google.*##+js(aopr, ga)
        off.example.com#@#+js()
        ##+js(nowebrtc)
        example.com##+js(acs, x)
        #@#+js(acs, x)
        @@||quiet.example.com^$document
        """)
        let index = builder.build().scriptlets
        func names(_ url: String) -> [String] { index.calls(for: URL(string: url)).map(\.name) }
        #expect(names("https://www.example.com/") == ["set-constant", "no-setTimeout-if"])
        #expect(names("https://shop.example.com/") == ["set-constant"])
        #expect(names("https://news.example.com/") == ["no-setTimeout-if"])
        #expect(names("https://off.example.com/") == [])
        #expect(names("https://quiet.example.com/") == [])
        #expect(names("https://www.google.co.uk/search") == ["abort-on-property-read"])
        #expect(names("https://other.com/") == [])
        #expect(index.count == 3)
    }

    @Test func exceptionsInOneGroupApplyToAnother() {
        var ads = ContentBlockerListBuilder(), unbreak = ContentBlockerListBuilder()
        ads.add(listText: "example.com##+js(set, a, 1)\n")
        unbreak.add(listText: "example.com#@#+js(set, a, 1)\n")
        var index = ads.build().scriptlets
        index.merge(unbreak.build().scriptlets)
        #expect(index.calls(for: URL(string: "https://example.com/")).isEmpty)
    }

    @Test func trustedScriptletsOnlyComeFromTrustedLists() throws {
        let line: Substring = "www.youtube.com##+js(trusted-rpfr, '\"adSlots\"', '\"no_ads\"', player?)"
        #expect(FilterRuleParser.parse(line) == .skipped(.scriptInjection))
        guard case .filters(let filters) = FilterRuleParser.parse(line, allowTrusted: true),
              case .scriptlet(let filter) = filters.first else { Issue.record("not kept"); return }
        #expect(filter.call == ScriptletCall(name: "trusted-replace-fetch-response",
                                             args: ["\"adSlots\"", "\"no_ads\"", "player?"]))
        // Turning one off is fine from any list.
        #expect(scriptlet("www.youtube.com#@#+js(trusted-rpfr, a, b)")?.isException == true)
        #expect(ScriptletCall.parse("rpnt, script, a, b")?.name == "trusted-replace-node-text")
        // Untrusted ones still come from anywhere.
        #expect(scriptlet("www.youtube.com##+js(json-prune-fetch-response, adPlacements, , propsToMatch, /player)") != nil)

        var untrusted = ContentBlockerListBuilder()
        untrusted.add(listText: String(line))
        #expect(untrusted.build().scriptlets.isEmpty)
    }

    @Test func listsCanBeLimitedToSomeSites() {
        var builder = ContentBlockerListBuilder()
        builder.add(listText: """
        youtube.com##+js(set, ytInitialPlayerResponse.adPlacements, undefined)
        m.youtube.com,example.com##+js(json-prune, adSlots)
        www.youtube.com##+js(trusted-rpfr, adSlots, no_ads, player?)
        example.com##+js(nostif, ad)
        youtube.com##.ad-banner
        ||ads.example^
        """, trusted: true, onlySites: ["youtube.com"])
        let build = builder.build()
        #expect(build.stats.convertedLines == 3)
        #expect(build.scriptlets.calls(for: URL(string: "https://www.youtube.com/watch")).map(\.name)
            == ["trusted-replace-fetch-response", "set-constant"])
        #expect(build.scriptlets.calls(for: URL(string: "https://m.youtube.com/")).map(\.name)
            == ["json-prune", "set-constant"])
        #expect(build.scriptlets.calls(for: URL(string: "https://example.com/")).isEmpty)
    }

    /// The YouTube rules uBlock Origin ships (December 2026) parse into calls we run.
    @Test func parsesYouTubesCurrentRules() throws {
        let lines = [
            #"www.youtube.com##+js(trusted-replace-xhr-response, /"adPlacements.*?([A-Z]"\}|"\}{2\,4})\}\]\,/, , /playlist\?list=|\/player(?:\?.+)?$|watch\?[tv]=/)"#,
            #"www.youtube.com##+js(json-prune-fetch-response, adPlacements adSlots playerResponse.adPlacements playerResponse.adSlots [].playerResponse.adPlacements [].playerResponse.adSlots, , propsToMatch, /\/player(\?|$)/)"#,
            ##"www.youtube.com##+js(trusted-edit-inbound-object, JSON.stringify, 0, [?.attestationRequest][?.context.client.userAgent=/channel|oaeb|eafg|yaf4/].playbackContext.contentPlaybackContext.referer=repl({"regex":"(?:#reloadxhr)?$"\,"replacement":"#reloadxhr"}))"##,
            #"www.youtube.com##+js(trusted-prevent-dom-bypass, Node.prototype.appendChild, fetch)"#,
        ]
        var calls: [ScriptletCall] = []
        for line in lines {
            guard case .filters(let filters) = FilterRuleParser.parse(Substring(line), allowTrusted: true),
                  case .scriptlet(let filter) = filters.first, let call = filter.call else {
                Issue.record("skipped: \(line)")
                continue
            }
            #expect(filter.include == ["www.youtube.com"])
            calls.append(call)
        }
        #expect(calls.first?.args == [#"/"adPlacements.*?([A-Z]"\}|"\}{2,4})\}\],/"#, "",
                                      #"/playlist\?list=|\/player(?:\?.+)?$|watch\?[tv]=/"#])
        #expect(calls[2].args.last
            == ##"[?.attestationRequest][?.context.client.userAgent=/channel|oaeb|eafg|yaf4/].playbackContext.contentPlaybackContext.referer=repl({"regex":"(?:#reloadxhr)?$","replacement":"#reloadxhr"})"##)
    }
}
