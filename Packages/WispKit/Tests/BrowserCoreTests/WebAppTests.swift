import Foundation
import Testing
@testable import BrowserCore

@Suite("Web apps")
struct WebAppTests {
    private func url(_ string: String) -> URL { URL(string: string)! }

    @Test func siteAndBundleIdentifier() throws {
        let id = try #require(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"))
        let app = WebApp(id: id, name: "Mail", startURL: url("https://mail.example.co.uk/inbox"))
        #expect(app.site == "example.co.uk")
        #expect(app.bundleIdentifier == "com.wisp.webapp.e621e1f8c36c495a93fc0c247a3e6e5f")
        #expect(WebApp(name: "File", startURL: url("file:///tmp/a.html")).site == nil)
    }

    @Test func codableRoundTrip() throws {
        let app = WebApp(name: "Figma", startURL: url("https://www.figma.com/files"), created: Date(timeIntervalSince1970: 1_700_000_000))
        let data = try JSONEncoder().encode(app)
        #expect(try JSONDecoder().decode(WebApp.self, from: data) == app)
    }

    @Test func suggestedNames() {
        #expect(WebAppNaming.suggestedName(title: "Inbox (3) - someone - Gmail", host: "mail.google.com") == "Gmail")
        #expect(WebAppNaming.suggestedName(title: "(3) Inbox", host: "example.com") == "Inbox")
        #expect(WebAppNaming.suggestedName(title: "[12] Chat", host: "example.com") == "Chat")
        #expect(WebAppNaming.suggestedName(title: "Messenger (99+)", host: "messenger.com") == "Messenger")
        #expect(WebAppNaming.suggestedName(title: "Design file | Figma", host: "figma.com") == "Figma")
        #expect(WebAppNaming.suggestedName(title: "Board — Linear", host: "linear.app") == "Linear")
        #expect(WebAppNaming.suggestedName(title: "Notes · Team", host: "example.com") == "Team")
        #expect(WebAppNaming.suggestedName(title: "Some page - A very long trailing segment name here", host: "figma.com") == "Figma")
        #expect(WebAppNaming.suggestedName(title: nil, host: "www.figma.com") == "Figma")
        #expect(WebAppNaming.suggestedName(title: "   ", host: "app.example.co.uk") == "Example")
        #expect(WebAppNaming.suggestedName(title: nil, host: "192.168.1.10") == "192.168.1.10")
    }

    @Test func fileNames() {
        #expect(WebAppNaming.fileName(for: "Gmail", existing: []) == "Gmail.app")
        #expect(WebAppNaming.fileName(for: "A/B: C", existing: []) == "A-B- C.app")
        #expect(WebAppNaming.fileName(for: "  ..hidden ", existing: []) == "hidden.app")
        #expect(WebAppNaming.fileName(for: "", existing: []) == "Web App.app")
        #expect(WebAppNaming.fileName(for: "...", existing: []) == "Web App.app")
        #expect(WebAppNaming.fileName(for: String(repeating: "a", count: 80), existing: []) == String(repeating: "a", count: 60) + ".app")
        #expect(WebAppNaming.fileName(for: "Gmail", existing: ["gmail.app"]) == "Gmail 2.app")
        #expect(WebAppNaming.fileName(for: "Gmail", existing: ["Gmail.app", "GMAIL 2.app"]) == "Gmail 3.app")
    }

    @Test func scopeIsTheAppsSite() {
        let app = WebApp(name: "Mail", startURL: url("https://mail.example.com/"))
        #expect(WebAppScope.isInside(url("https://mail.example.com/inbox"), app: app))
        #expect(WebAppScope.isInside(url("https://accounts.example.com/login"), app: app))
        #expect(WebAppScope.isInside(url("http://example.com/"), app: app))
        #expect(WebAppScope.isInside(url("about:blank"), app: app))
        #expect(!WebAppScope.isInside(url("https://example.org/"), app: app))
        #expect(!WebAppScope.isInside(url("https://notexample.com/"), app: app))
        #expect(!WebAppScope.isInside(url("file:///tmp/a.html"), app: app))
        #expect(!WebAppScope.isInside(url("about:settings"), app: app))
        let hosted = WebApp(name: "Site", startURL: url("https://alice.github.io/"))
        #expect(!WebAppScope.isInside(url("https://bob.github.io/"), app: hosted))
    }

    @Test func badgeCounts() {
        #expect(BadgeCount.from(title: "(3) Inbox") == 3)
        #expect(BadgeCount.from(title: "[12] Chat") == 12)
        #expect(BadgeCount.from(title: "Inbox (5) - someone@example.com - Gmail") == 5)
        #expect(BadgeCount.from(title: "Messenger (99+)") == 99)
        #expect(BadgeCount.from(title: "Slack | 2 new messages") == nil)
        #expect(BadgeCount.from(title: "Home") == nil)
        #expect(BadgeCount.from(title: "(0) X") == nil)
        #expect(BadgeCount.from(title: "Report (2024)") == nil)
        #expect(BadgeCount.from(title: "Report (2024) (4)") == 4)
        #expect(BadgeCount.from(title: "Notes (draft)") == nil)
        #expect(BadgeCount.from(title: "(3]") == nil)
        #expect(BadgeCount.from(title: "") == nil)
    }

    @Test func badgeLabels() {
        #expect(BadgeCount.label(nil) == nil)
        #expect(BadgeCount.label(0) == nil)
        #expect(BadgeCount.label(7) == "7")
        #expect(BadgeCount.label(99) == "99")
        #expect(BadgeCount.label(100) == "99+")
    }
}
