import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Who Wisp thinks is asking when a page or a frame wants the camera, microphone or location. WebKit only asks for
/// pages that are on screen, and a Yes would make macOS ask about the test program, so these hand the delegate
/// methods real frames from a real page instead, and always answer No.
@MainActor
@Suite("Site permissions in WebKit", .serialized)
struct SitePermissionWebTests {
    private final class Frames: NSObject, WKScriptMessageHandler {
        var frames: [WKFrameInfo] = []
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            frames.append(message.frameInfo)
        }
    }

    private final class Asked { var requests: [SitePermissionRequest] = [] }

    private struct Page {
        let controller: TabWebController
        let tab: BrowserTab
        let webView: WKWebView
        /// The page itself first, then its frame.
        let frames: [WKFrameInfo]
    }

    private func open(_ html: String, at address: String = "https://meet.example/room", frames count: Int = 1,
                      isPrivate: Bool = false) async throws -> Page {
        let tab = BrowserTab()
        let profile = WebProfile(id: "test", isPrivate: isPrivate, dataStore: .nonPersistent())
        profile.httpsOnly = false // else the plain-HTTP page here is tried over HTTPS
        let controller = TabWebController(tab: tab, profile: profile)
        let webView = controller.ensureWebView()
        let found = Frames()
        let content = webView.configuration.userContentController
        content.add(found, name: "frame")
        content.addUserScript(WKUserScript(source: "webkit.messageHandlers.frame.postMessage(0)", injectionTime: .atDocumentEnd,
                                           forMainFrameOnly: false))
        webView.loadHTMLString(html, baseURL: URL(string: address)!)
        for _ in 0..<500 where found.frames.count < count || webView.isLoading { try await Task.sleep(for: .milliseconds(20)) }
        try #require(found.frames.count == count)
        return Page(controller: controller, tab: tab, webView: webView,
                    frames: found.frames.sorted { $0.isMainFrame && !$1.isMainFrame })
    }

    private func ask(_ type: WKMediaCaptureType, from frame: Int, of page: Page) async throws -> SitePermissionRequest {
        let asked = Asked()
        PageDialogs.decidePermission = { request, _ in asked.requests.append(request); return false }
        defer { PageDialogs.decidePermission = nil }
        let info = page.frames[frame]
        let answer = await page.controller.webView(page.webView, decideMediaCapturePermissionsFor: info.securityOrigin,
                                                   initiatedBy: info, type: type)
        #expect(answer == .deny)
        return try #require(asked.requests.first)
    }

    /// WebKit looks for these by their Objective-C names. A Swift method with a near-miss name compiles fine and is
    /// never called: that's how Wisp's camera question went unseen behind WebKit's own.
    @Test func webKitFindsTheMethods() {
        #expect(TabWebController.instancesRespond(to: NSSelectorFromString(
            "webView:requestMediaCapturePermissionForOrigin:initiatedByFrame:type:decisionHandler:")))
    }

    @Test func thePageItself() async throws {
        let page = try await open("<p>hi</p>")
        let request = try await ask(.cameraAndMicrophone, from: 0, of: page)
        #expect(request == SitePermissionRequest(permissions: [.camera, .microphone], site: "meet.example",
                                                 host: "meet.example", isPrivate: false))
        #expect(page.tab.askedPermissions == [.camera, .microphone])
    }

    @Test func aFrameOfTheSameSiteCountsAsTheSite() async throws {
        let page = try await open("<iframe srcdoc='hi'></iframe>", frames: 2)
        let request = try await ask(.camera, from: 1, of: page)
        #expect(request.site == "meet.example" && request.embeddedIn == nil && request.canRemember)
    }

    @Test func aFrameOfAnotherSiteIsNamedAndNeverRemembered() async throws {
        // A sandboxed frame has an origin of its own, like another site's.
        let page = try await open("<iframe sandbox='allow-scripts' srcdoc='hi'></iframe>", frames: 2)
        let request = try await ask(.camera, from: 1, of: page)
        #expect(request.embeddedIn == "meet.example" && !request.canRemember)
        #expect(page.tab.askedPermissions.isEmpty)
    }

    /// `webView.url` changes the moment another page starts loading. The old page must still be known by its own name.
    @Test func aPageCantBorrowTheNextSitesAnswer() async throws {
        let page = try await open("<iframe srcdoc='hi'></iframe>", at: "https://evil.example/", frames: 2)
        page.webView.load(URLRequest(url: URL(string: "https://meet.example.invalid/")!))
        #expect(page.webView.url?.host() == "meet.example.invalid")
        for frame in [0, 1] {
            let request = try await ask(.camera, from: frame, of: page)
            #expect(request.site == "evil.example" && request.embeddedIn == nil)
        }
        page.webView.stopLoading()
    }

    @Test func plainHTTPAndPrivateWindowsAreNotRemembered() async throws {
        let plain = try await ask(.camera, from: 0, of: open("<p>hi</p>", at: "http://meet.example/"))
        #expect(plain.site == nil && plain.host == "meet.example" && !plain.canRemember)
        let secret = try await ask(.microphone, from: 0, of: open("<p>hi</p>", isPrivate: true))
        #expect(secret.isPrivate && !secret.canRemember)
    }

    @Test func leavingThePageForgetsWhatItAskedFor() async throws {
        let page = try await open("<p>hi</p>")
        _ = try await ask(.camera, from: 0, of: page)
        page.webView.loadHTMLString("<p>next</p>", baseURL: URL(string: "https://meet.example/next")!)
        for _ in 0..<250 where !page.tab.askedPermissions.isEmpty { try await Task.sleep(for: .milliseconds(20)) }
        #expect(page.tab.askedPermissions.isEmpty)
    }

    #if compiler(>=6.4)
    @Test func location() async throws {
        guard #available(macOS 27.0, *) else { return }
        // WebKit finds the method by this name; a typo would just leave location refused.
        #expect(TabWebController.instancesRespond(to: NSSelectorFromString(
            "webView:requestGeolocationPermissionForOrigin:initiatedByFrame:decisionHandler:")))
        let page = try await open("<p>hi</p>", at: "https://maps.example/")
        let asked = Asked()
        PageDialogs.decidePermission = { request, _ in asked.requests.append(request); return false }
        defer { PageDialogs.decidePermission = nil }
        let answer = await page.controller.webView(page.webView, requestGeolocationPermissionFor: page.frames[0].securityOrigin,
                                                   initiatedBy: page.frames[0])
        #expect(answer == .deny)
        #expect(asked.requests.first?.permissions == [.location] && asked.requests.first?.site == "maps.example")
    }
    #endif
}
