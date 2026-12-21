import BrowserCore
import Foundation
import Testing
import WebKit
@testable import WebEngine

/// The assistant's page actions on real (off-screen) pages: the control list, clicking, typing, submitting,
/// scrolling, and the fields it must never type into.
@MainActor
@Suite("Page actions on a page", .serialized)
struct PageActionsWebTests {
    static let shop = """
    <html><head><style>body{font:14px sans-serif} .tall{height:2400px}</style></head><body>
    <form role="search" action="/search" onsubmit="event.preventDefault(); document.title = 'searched:' + this.q.value">
      <input type="search" name="q" placeholder="Search the shop"><button>Search</button>
    </form>
    <h1>Ceramic mug</h1>
    <button id="add" onclick="this.dataset.clicks = (+(this.dataset.clicks || 0) + 1)">Add to cart</button>
    <button disabled>Buy now</button>
    <a href="#returns">Shipping &amp; returns</a>
    <span hidden><button>Hidden button</button></span>
    <button style="opacity:0" aria-label="Play Ceramic mug song">▶</button>
    <input style="opacity:0" name="trap" placeholder="Leave empty">
    <form id="signup" onsubmit="event.preventDefault(); document.title = 'signed up'">
      <label>Email <input type="email" name="email"></label>
      <label>Password <input type="password" name="password"></label>
      <input name="cc" autocomplete="cc-number" placeholder="Card">
      <button type="submit">Sign up</button>
    </form>
    <div class="tall"></div>
    <h2 id="reviews">Customer reviews</h2>
    <div class="tall"></div>
    </body></html>
    """

    private func load(_ html: String) async throws -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 900, height: 700), configuration: configuration)
        webView.loadHTMLString(html, baseURL: URL(string: "https://shop.example/mug")!)
        for _ in 0..<250 where webView.isLoading || webView.url == nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        return webView
    }

    private func controls(_ webView: WKWebView) async throws -> [PageControl] {
        var list: [PageControl]?
        for _ in 0..<100 where list?.isEmpty ?? true {
            list = await PageActionsScript.controls(in: webView)
            if list?.isEmpty ?? true { try await Task.sleep(for: .milliseconds(20)) }
        }
        return try #require(list)
    }

    private func evaluate(_ script: String, in webView: WKWebView) async throws -> Any? {
        try await webView.evaluateJavaScript(script)
    }

    @Test func listsWhatAPersonSees() async throws {
        let webView = try await load(Self.shop)
        let list = try await controls(webView)
        let labels = list.map(\.label)
        #expect(labels.contains("Search the shop"))
        #expect(labels.contains("Add to cart"))
        #expect(labels.contains("Customer reviews"))
        #expect(!labels.contains("Hidden button"))
        #expect(labels.contains("Play Ceramic mug song")) // fades in on hover, like a search result's Play
        #expect(!labels.contains("Leave empty")) // a see-through field isn't one to type in
        let search = try #require(list.first { $0.label == "Search the shop" })
        #expect(search.kind == .field && search.inputType == "search" && search.form == .search)
        let signUp = try #require(list.first { $0.label == "Sign up" })
        #expect(signUp.isSubmit && signUp.form == .other && signUp.clickNeedsConfirmation)
        let email = try #require(list.first { $0.label == "Email" })
        #expect(email.kind == .field && !email.isPrivateField)
        #expect(try #require(list.first { $0.label == "Password" }).isPrivateField)
        #expect(try #require(list.first { $0.label == "Card" }).isPrivateField)
        let reviews = try #require(list.first { $0.label == "Customer reviews" })
        #expect(reviews.kind == .section && !reviews.isOnScreen)
        #expect(list.first { $0.label == "Shipping & returns" }?.kind == .link)
    }

    @Test func clicksAButton() async throws {
        let webView = try await load(Self.shop)
        let add = try #require(PageControlMatcher.best(for: "add to cart", purpose: .click, in: try await controls(webView)))
        #expect(await PageActionsScript.click(add, in: webView) == .done)
        let clicks = try await evaluate("document.getElementById('add').dataset.clicks", in: webView) as? String
        #expect(clicks == "1")
        let buy = try #require(PageControlMatcher.best(for: "buy now", purpose: .click, in: try await controls(webView)))
        #expect(await PageActionsScript.click(buy, in: webView) == .disabled)
    }

    @Test func typesAndSearches() async throws {
        let webView = try await load(Self.shop)
        let search = try #require(PageControlMatcher.best(for: "search box", purpose: .fill, in: try await controls(webView)))
        #expect(await PageActionsScript.fill(search, text: "teapot", submit: true, in: webView) == .done)
        let title = try await evaluate("document.title", in: webView) as? String
        #expect(title == "searched:teapot")
    }

    @Test func typesWithoutSubmitting() async throws {
        let webView = try await load(Self.shop)
        let email = try #require(PageControlMatcher.best(for: "email", purpose: .fill, in: try await controls(webView)))
        #expect(await PageActionsScript.fill(email, text: "someone@example.com", submit: false, in: webView) == .done)
        let value = try await evaluate("document.querySelector('[name=email]').value", in: webView) as? String
        #expect(value == "someone@example.com")
        let title = try await evaluate("document.title", in: webView) as? String
        #expect(title != "signed up")
    }

    @Test func neverTypesIntoPasswordOrCardFields() async throws {
        let webView = try await load(Self.shop)
        let list = try await controls(webView)
        for label in ["Password", "Card"] {
            let field = try #require(list.first { $0.label == label })
            #expect(await PageActionsScript.fill(field, text: "secret", submit: false, in: webView) == .refused)
            // Even a control that claims not to be private is checked again on the page.
            var disguised = field
            disguised.inputType = "text"
            disguised.autocomplete = nil
            disguised.name = "x"
            disguised.label = label == "Password" ? "Password" : "Card"
            if !disguised.isPrivateField {
                #expect(await PageActionsScript.fill(disguised, text: "secret", submit: false, in: webView) == .refused)
            }
        }
        let value = try await evaluate("document.querySelector('[name=password]').value + document.querySelector('[name=cc]').value",
                                       in: webView) as? String
        #expect(value == "")
    }

    @Test func scrollsToASection() async throws {
        let webView = try await load(Self.shop)
        let reviews = try #require(PageControlMatcher.best(for: "reviews", purpose: .scroll, in: try await controls(webView)))
        #expect(await PageActionsScript.scroll(to: reviews, in: webView) == .done)
        var top = 0.0
        for _ in 0..<150 where top < 1000 {
            try await Task.sleep(for: .milliseconds(20))
            top = (try await evaluate("window.scrollY", in: webView) as? Double) ?? 0
        }
        #expect(top > 1000)
    }

    @Test func aChangedPageIsntActedOn() async throws {
        let webView = try await load(Self.shop)
        let add = try #require(try await controls(webView).first { $0.label == "Add to cart" })
        _ = try await evaluate("document.getElementById('add').textContent = 'Remove from cart'", in: webView)
        #expect(await PageActionsScript.click(add, in: webView) == .gone)
        _ = try await load("<p>Another page</p>")
        let fresh = try await load(Self.shop)
        #expect(await PageActionsScript.click(add, in: fresh) == .gone) // no list made on this page yet
    }
}
