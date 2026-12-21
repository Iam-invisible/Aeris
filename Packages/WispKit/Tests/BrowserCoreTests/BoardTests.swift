import BrowserCore
import Foundation
import Testing

@Suite("Canvas and Live Tabs")
struct BoardTests {
    let url = URL(string: "https://example.com/score")!

    @Test func zoomKeepsAnchorAndFitShowsNegativeCoordinates() throws {
        var view = CanvasViewport()
        view.offset = CGSize(width: 40, height: -100)
        let anchor = CGPoint(x: 320, y: 240)
        let before = view.world(anchor)
        view.setZoom(3, at: anchor)
        #expect(view.world(anchor) == before)
        #expect(view.zoom == 2)
        let cards = [CanvasCard(content: .note("One"), title: "Note", center: CGPoint(x: -500, y: -200)),
                     CanvasCard(content: .website(url), title: "Site", center: CGPoint(x: 1000, y: 300))]
        view.fit(cards, in: CGSize(width: 720, height: 400))
        for card in cards {
            #expect(view.screen(card.frame.origin).x >= 31)
            #expect(view.screen(CGPoint(x: card.frame.maxX, y: card.frame.maxY)).x <= 689)
        }
        let data = try JSONEncoder().encode(cards)
        #expect(try JSONDecoder().decode([CanvasCard].self, from: data) == cards)
        #expect(cards[0].adjusting(by: CGSize(width: -900, height: 9000), resizing: true).size == CGSize(width: 220, height: 1400))
        #expect(cards[0].adjusting(by: CGSize(width: 50, height: -10), resizing: false).midX == -450)
    }

    @Test func previewsAreIndependentEvenForTwoCopiesOfOneSite() {
        let first = CanvasCard(content: .website(url), title: "First", center: .zero)
        let second = CanvasCard(content: .website(url), title: "Second", center: .zero)
        var active = CanvasPreviews()
        #expect(active.count == 0)
        active.start(first)
        active.start(second)
        active.start(second)
        #expect(active.count == 2)
        #expect(active.contains(first.id) && active.contains(second.id))
        active.stop(first.id)
        #expect(!active.contains(first.id) && active.contains(second.id))
        active.stop(second.id)
        #expect(active.count == 0)
    }

    @Test func switchingMoviesKeepsWebsitesRunning() {
        let site = CanvasCard(content: .website(url), title: "Site", center: .zero)
        let movie = CanvasCard.Content.movie(URL(fileURLWithPath: "/demo.mov"))
        let first = CanvasCard(content: movie, title: "First", center: .zero)
        let second = CanvasCard(content: movie, title: "Second", center: .zero)
        var active = CanvasPreviews()
        active.start(site)
        active.start(first)
        active.start(second)
        #expect(active.count == 2)
        #expect(active.contains(site.id))
        #expect(!active.contains(first.id) && active.contains(second.id))
    }

    @Test func rejectsLocalAndCredentialURLs() {
        #expect(CanvasCard.accepts(url))
        for value in ["file:///tmp/test", "javascript:alert(1)", "https://user:pass@example.com", "about:blank"] {
            #expect(!CanvasCard.accepts(URL(string: value)!))
        }
    }

    @Test func checksAndFailureRecovery() throws {
        let now = Date(timeIntervalSince1970: 100)
        var pin = LiveTab(url: url, title: "Scores", selector: "#score", text: " 1   – 0 ", now: now)
        #expect(pin.due(open: true, now: now + 5))
        #expect(!pin.due(open: false, now: now + 299))
        #expect(pin.due(open: false, now: now + 300))
        for n in 1...3 { pin.update(nil, fetched: true, now: now + Double(n * 300)) }
        #expect(pin.reading.lastValue == "1 – 0")
        #expect(!pin.due(open: false, now: now + 1200))
        pin.update(" 2 – 0", fetched: false, now: now + 1201)
        #expect(pin.reading.failures == 0)
        #expect(pin.reading.lastValue == "2 – 0")
        pin.paused = true
        #expect(!pin.due(open: true, now: now + 2000))
        #expect(!pin.due(open: false, now: now + 3000))
        #expect(try JSONDecoder().decode(LiveTab.self, from: JSONEncoder().encode(pin)) == pin)
    }
}
