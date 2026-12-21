import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// The cookie pop-up rejecter in a real web view, against pop-ups built like the real platforms'.
@MainActor
@Suite("Cookie pop-ups in WebKit", .serialized)
struct ConsentRejectWebTests {
    func clicks(on html: String, site: String = "https://news.test/", profile: WebProfile? = nil,
                wait: Duration = .milliseconds(900)) async throws -> [String] {
        let profile = profile ?? Self.profile()
        let controller = TabWebController(tab: BrowserTab(), profile: profile)
        let webView = controller.ensureWebView()
        webView.loadSimulatedRequest(URLRequest(url: URL(string: site)!),
                                     responseHTML: "<!doctype html><script>window.clicks = []</script>" + html)
        try await Task.sleep(for: .milliseconds(100))
        for _ in 0..<200 where webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: wait)
        return try await webView.evaluateJavaScript("window.clicks") as? [String] ?? []
    }

    static func profile() -> WebProfile {
        let profile = WebProfile(id: "test", isPrivate: true, dataStore: .nonPersistent())
        profile.setUserScript(ConsentRejectScript.make(), named: ConsentRejectScript.name, requiresShields: true)
        return profile
    }

    static let oneTrust = """
    <div id="onetrust-banner-sdk">
      <button id="onetrust-accept-btn-handler" onclick="clicks.push('accept')">Accept all</button>
      <button id="onetrust-reject-all-handler" onclick="clicks.push('reject')">Reject all</button>
    </div>
    """

    @Test func clicksRejectNeverAccept() async throws {
        #expect(try await clicks(on: Self.oneTrust) == ["reject"])
    }

    @Test func findsPopUpsThatArriveLate() async throws {
        let late = """
        <script>
        setTimeout(() => {
          const box = document.createElement('div');
          box.className = 'qc-cmp2-container';
          box.innerHTML = '<div class="qc-cmp2-summary-buttons"><button onclick="clicks.push(\\'more\\')">More options</button>' +
            '<button onclick="clicks.push(\\'reject\\')">Reject all</button><button onclick="clicks.push(\\'accept\\')">Accept</button></div>';
          document.body.appendChild(box);
        }, 700);
        </script>
        """
        #expect(try await clicks(on: late, wait: .milliseconds(1800)) == ["reject"])
    }

    @Test func rejectsInsideShadowRootsAndSettingsPanels() async throws {
        let usercentrics = """
        <div id="usercentrics-root"></div>
        <script>
        const root = document.getElementById('usercentrics-root').attachShadow({ mode: 'open' });
        root.innerHTML = '<button data-testid="uc-accept-all-button" onclick="clicks.push(\\'accept\\')">OK</button>' +
          '<button data-testid="uc-deny-all-button" onclick="clicks.push(\\'deny\\')">Deny</button>';
        </script>
        """
        #expect(try await clicks(on: usercentrics) == ["deny"])

        // OneTrust without a reject button on the banner: open settings, then "Reject all" there.
        let twoStep = """
        <div id="onetrust-banner-sdk">
          <button id="onetrust-accept-btn-handler" onclick="clicks.push('accept')">Accept</button>
          <button id="onetrust-pc-btn-handler" onclick="clicks.push('settings'); document.getElementById('pc').innerHTML =
            '<button class=ot-pc-refuse-all-handler onclick=clicks.push(&quot;refuse&quot;)>Reject all</button>'">Settings</button>
        </div>
        <div id="pc"></div>
        """
        #expect(try await clicks(on: twoStep, wait: .milliseconds(1500)) == ["settings", "refuse"])
    }

    /// Built like replit.com's own banner: utility classes only, plain Accept / Reject buttons.
    @Test func rejectsSitesOwnBanners() async throws {
        let own = """
        <div data-consent-ui="true"><div role="dialog" aria-label="Cookie preferences" class="flex box-border">
          <p>We use cookies and similar technologies. Some are necessary to run the site.</p>
          <div class="flex"><button onclick="clicks.push('accept')">Accept</button>
          <button onclick="clicks.push('reject')"><span>Reject</span></button></div>
        </div></div>
        """
        #expect(try await clicks(on: own) == ["reject"])

        let german = ##"<section id="privacy"><p>Wir verwenden Cookies.</p><a href="#" onclick="clicks.push('accept'); return false">Alle akzeptieren</a> <a href="#" onclick="clicks.push('reject'); return false">Nur notwendige Cookies</a></section>"##
        #expect(try await clicks(on: german) == ["reject"])
    }

    @Test func leavesOtherDeclineButtonsAlone() async throws {
        // A "Decline" that has nothing to do with cookies.
        let invite = #"<div role="dialog"><p>Join the meeting?</p><button onclick="clicks.push('accept')">Accept</button><button onclick="clicks.push('decline')">Decline</button></div>"#
        #expect(try await clicks(on: invite) == [])
        // Cookie text, but no accept choice next to it (e.g. a settings page): not a pop-up.
        let settings = #"<div><p>Manage cookie settings for your account.</p><button onclick="clicks.push('reject')">Reject</button></div>"#
        #expect(try await clicks(on: settings) == [])
    }

    @Test func leavesUnknownBannersAndShieldsOffSitesAlone() async throws {
        // Buttons that don't clearly say "reject" (here "No thanks") are left alone.
        let unknown = #"<div class="cookie-banner">We use cookies. <button onclick="clicks.push('accept')">OK</button><button onclick="clicks.push('no')">No thanks</button></div>"#
        #expect(try await clicks(on: unknown) == [])

        let profile = Self.profile()
        profile.shieldsOffSites = ["news.test"]
        #expect(try await clicks(on: Self.oneTrust, profile: profile) == [])
    }
}
