import Foundation
import Testing
@testable import BrowserCore

@Suite("Password sites")
struct PasswordSiteTests {
    private func url(_ string: String) -> URL { URL(string: string)! }

    @Test func hostIsLowercasedAndWebOnly() {
        #expect(LoginSite.host(of: url("https://Accounts.Example.COM/login")) == "accounts.example.com")
        #expect(LoginSite.host(of: url("http://localhost:3000/")) == "localhost")
        #expect(LoginSite.host(of: url("http://[::1]:8080/")) == "::1")
        #expect(LoginSite.host(of: url("file:///Users/someone/page.html")) == nil)
        #expect(LoginSite.host(of: url("about:blank")) == nil)
        #expect(LoginSite.host(of: url("ftp://example.com")) == nil)
    }

    @Test func registrableSite() {
        #expect(LoginSite.site(forHost: "example.com") == "example.com")
        #expect(LoginSite.site(forHost: "www.example.com") == "example.com")
        #expect(LoginSite.site(forHost: "a.b.mail.example.com") == "example.com")
        #expect(LoginSite.site(forHost: "mail.example.co.uk") == "example.co.uk")
        #expect(LoginSite.site(forHost: "www.example.co.uk") == "example.co.uk")
        #expect(LoginSite.site(forHost: "shop.example.com.au") == "example.com.au")
        #expect(LoginSite.site(forHost: "login.example.co.jp") == "example.co.jp")
        #expect(LoginSite.site(forHost: "alice.github.io") == "alice.github.io")
        #expect(LoginSite.site(forHost: "docs.alice.github.io") == "alice.github.io")
        #expect(LoginSite.site(forHost: "my-app.vercel.app") == "my-app.vercel.app")
        #expect(LoginSite.site(forHost: "github.io") == "github.io")
        #expect(LoginSite.site(forHost: "localhost") == "localhost")
        #expect(LoginSite.site(forHost: "192.168.1.10") == "192.168.1.10")
        #expect(LoginSite.site(forHost: "::1") == "::1")
        #expect(LoginSite.site(forHost: "Example.COM") == "example.com")
    }

    @Test func fillsOnlyOnSecurePagesOrLocalDevelopment() {
        #expect(LoginSite.canFill(url("https://example.com/login")))
        #expect(!LoginSite.canFill(url("http://example.com/login")))
        #expect(LoginSite.canFill(url("http://localhost:8080/")))
        #expect(LoginSite.canFill(url("http://127.0.0.1/")))
        #expect(LoginSite.canFill(url("http://[::1]/")))
        #expect(LoginSite.canFill(url("http://app.localhost/")))
        #expect(LoginSite.canFill(url("http://myapp.test/")))
        #expect(!LoginSite.canFill(url("http://test.example.com/")))
        #expect(!LoginSite.canFill(url("file:///tmp/a.html")))
        #expect(!LoginSite.canFill(url("data:text/html,hi")))
    }

    @Test func matchRanksExactHostAboveSameSite() {
        let login = SavedLogin(host: "accounts.example.com", username: "user@example.com", password: "x")
        #expect(LoginSite.match(login, url: url("https://accounts.example.com/signin")) == .exactHost)
        #expect(LoginSite.match(login, url: url("https://www.example.com/")) == .sameSite)
        #expect(LoginSite.match(login, url: url("https://example.org/")) == nil)
        #expect(LoginSite.match(login, url: url("https://notexample.com/")) == nil)
        #expect(LoginSite.Match.exactHost > .sameSite)
        // "www." doesn't count as a different host.
        let bare = SavedLogin(host: "example.com", username: "a", password: "x")
        #expect(LoginSite.match(bare, url: url("https://www.example.com/")) == .exactHost)
    }

    @Test func sharedHostingSubdomainsDontMatchEachOther() {
        let alice = SavedLogin(host: "alice.github.io", username: "alice", password: "x")
        #expect(LoginSite.match(alice, url: url("https://bob.github.io/")) == nil)
        #expect(LoginSite.match(alice, url: url("https://alice.github.io/")) == .exactHost)
        #expect(LoginSite.match(alice, url: url("https://blog.alice.github.io/")) == .sameSite)
        let uk = SavedLogin(host: "shop.one.co.uk", username: "a", password: "x")
        #expect(LoginSite.match(uk, url: url("https://two.co.uk/")) == nil)
        #expect(LoginSite.match(uk, url: url("https://www.one.co.uk/")) == .sameSite)
    }

    @Test func loginsSortExactHostThenRecentThenUsername() {
        let old = Date(timeIntervalSince1970: 1_000)
        let newer = Date(timeIntervalSince1970: 2_000)
        let newest = Date(timeIntervalSince1970: 3_000)
        let exact = SavedLogin(host: "www.example.com", username: "zed", password: "x", created: old)
        let siteRecent = SavedLogin(host: "accounts.example.com", username: "b", password: "x", created: old, lastUsed: newest)
        let siteOlderB = SavedLogin(host: "example.com.evil.net", username: "evil", password: "x", created: newest)
        let siteModified = SavedLogin(host: "login.example.com", username: "c", password: "x", created: newer)
        let tieA = SavedLogin(host: "id.example.com", username: "Alpha", password: "x", created: old)
        let tieB = SavedLogin(host: "id.example.com", username: "beta", password: "x", created: old)
        let other = SavedLogin(host: "example.org", username: "o", password: "x", created: newest)
        let result = LoginSite.logins([other, tieB, siteOlderB, siteModified, tieA, siteRecent, exact],
                                      for: url("https://www.example.com/login"))
        #expect(result.map(\.username) == ["zed", "b", "c", "Alpha", "beta"])
        #expect(LoginSite.logins([exact], for: url("about:blank")).isEmpty)
    }

    @Test func typedTextNarrowsLoginsStartFirst() {
        let names = ["work.anna@example.com", "Ánna", "joanna", "bob", "anna_b+news@example.com", "Banana"]
        let logins = names.map { SavedLogin(host: "example.com", username: $0, password: "x") }
        #expect(LoginSite.logins(logins, matching: "").map(\.username) == names)
        #expect(LoginSite.logins(logins, matching: "  ").map(\.username) == names)
        // Start of the username, then the start of a word in it, then anywhere; ties keep their order.
        #expect(LoginSite.logins(logins, matching: "ANNA").map(\.username)
                == ["Ánna", "anna_b+news@example.com", "work.anna@example.com", "joanna"])
        #expect(LoginSite.logins(logins, matching: "news").map(\.username) == ["anna_b+news@example.com"])
        #expect(LoginSite.logins(logins, matching: "zzz").isEmpty)
    }
}
