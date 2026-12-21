import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// Spaces that keep their own data: separate cookie jars on disk, deleted with the Space.
@MainActor
@Suite("Space profiles", .serialized)
struct SpaceProfileWebTests {
    @Test func isolatedSpacesDontShareCookies() async throws {
        let workID = UUID(), playID = UUID()
        do {
            let work = WebProfile.isolated(spaceID: workID)
            let play = WebProfile.isolated(spaceID: playID)
            #expect(work.dataStore.isPersistent)
            #expect(work.dataStore.identifier == workID)
            #expect(work.id != play.id)

            let cookie = try #require(HTTPCookie(properties: [
                .name: "session", .value: "work", .domain: "mail.test", .path: "/",
                .expires: Date.now.addingTimeInterval(3600),
            ]))
            await work.dataStore.httpCookieStore.setCookie(cookie)
            #expect(await work.dataStore.httpCookieStore.allCookies().contains { $0.name == "session" })
            #expect(await !play.dataStore.httpCookieStore.allCookies().contains { $0.name == "session" })

            // A tab in the Space uses the Space's store.
            let controller = TabWebController(tab: BrowserTab(), profile: work)
            let webView = controller.ensureWebView()
            #expect(webView.configuration.websiteDataStore === work.dataStore)
            controller.tearDown()
        }
        // Deleting the Space deletes its store (once nothing uses it).
        var removed = false
        for _ in 0..<10 where !removed {
            try await Task.sleep(for: .milliseconds(200))
            removed = (try? await WebProfile.removeIsolatedData(spaceID: workID)) != nil
        }
        #expect(removed)
        try? await WebProfile.removeIsolatedData(spaceID: playID)
        let identifiers = await WKWebsiteDataStore.allDataStoreIdentifiers
        #expect(!identifiers.contains(workID))
    }
}
