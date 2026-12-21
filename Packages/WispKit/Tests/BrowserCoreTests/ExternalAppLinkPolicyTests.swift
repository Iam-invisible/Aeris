import Foundation
import Testing
@testable import BrowserCore

@Suite("External app links")
struct ExternalAppLinkPolicyTests {
    @Test func requiresAnExplicitVisibleMainFrameLink() throws {
        let url = try #require(URL(string: "mailto:demo@example.test"))
        for mask in 0..<16 {
            let allowed = ExternalAppLinkPolicy.mayAsk(for: url, linkActivated: mask & 1 != 0,
                mainFrame: mask & 2 != 0, visible: mask & 4 != 0, restoring: mask & 8 != 0)
            #expect(allowed == (mask == 7))
        }
    }

    @Test(arguments: ["safari", "X-SAFARI-HTTPS", "x-safari-reader", "safari-web-extension", "x-webkit-app"])
    func browserSchemesAreBlockedEvenForClicks(_ scheme: String) throws {
        let url = try #require(URL(string: "\(scheme)://example.test"))
        #expect(!ExternalAppLinkPolicy.mayAsk(for: url, linkActivated: true, mainFrame: true,
                                             visible: true, restoring: false))
    }

    @Test func anUnrelatedSchemeCannotOpenSafari() {
        for id in [nil, "", "com.apple.Safari", "com.apple.SafariTechnologyPreview", "com.wisp.browser"] {
            #expect(!ExternalAppLinkPolicy.allowsHandler(bundleID: id, appName: "Browser.app"))
        }
        #expect(!ExternalAppLinkPolicy.allowsHandler(bundleID: "test.alias", appName: "Safari.app"))
        #expect(ExternalAppLinkPolicy.allowsHandler(bundleID: "com.apple.mail", appName: "Mail.app"))
    }
}
