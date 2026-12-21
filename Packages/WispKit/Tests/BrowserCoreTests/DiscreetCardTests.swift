import CoreGraphics
import Foundation
import Testing
@testable import BrowserCore

@Suite("Discreet card")
struct DiscreetCardTests {
    private let page = CGSize(width: 1000, height: 700)

    @Test func startsSmallInTheBottomCorner() {
        let frame = DiscreetCard().frame(in: page)
        #expect(frame == CGRect(x: 752, y: 512, width: 230, height: 170))
        #expect(!BrowserSettings().discreetCard.isOn)
    }

    @Test func movesAndStaysOnThePage() {
        let moved = DiscreetCard().moved(by: CGSize(width: -100, height: -50), in: page)
        #expect(moved.frame(in: page).origin == CGPoint(x: 652, y: 462))
        let far = DiscreetCard().moved(by: CGSize(width: -5000, height: 5000), in: page)
        #expect(far.frame(in: page).origin == CGPoint(x: 6, y: 700 - 170 - 6))
        // Where it stopped is what's kept, so dragging back works at once.
        #expect(far.moved(by: CGSize(width: 10, height: 0), in: page).frame(in: page).minX == 16)
    }

    @Test func resizingKeepsTheTopLeftCorner() {
        let start = DiscreetCard().moved(by: CGSize(width: -300, height: -300), in: page)
        let bigger = start.resized(by: CGSize(width: 60, height: 40), in: page)
        #expect(bigger.frame(in: page).origin == start.frame(in: page).origin)
        #expect(bigger.frame(in: page).size == CGSize(width: 290, height: 210))
        let tiny = start.resized(by: CGSize(width: -900, height: -900), in: page).frame(in: page)
        #expect(tiny.size == CGSize(width: DiscreetCard.minWidth, height: DiscreetCard.minHeight))
        #expect(tiny.origin == start.frame(in: page).origin)
    }

    @Test func fitsAWindowThatGotSmall() {
        let small = CGSize(width: 140, height: 80)
        #expect(CGRect(origin: .zero, size: small).contains(DiscreetCard().frame(in: small)))
    }

    @Test func wordsStayReadableLongerThanTheBackground() {
        var card = DiscreetCard()
        card.opacity = 0
        #expect(card.backgroundOpacity == 0.05)
        #expect(card.contentOpacity > 0.4)
        card.opacity = 1
        #expect(card.contentOpacity == 1)
    }

    @Test func savedWithTheSettings() throws {
        var settings = BrowserSettings()
        settings.discreetCard.isOn = true
        settings.discreetCard.opacity = 0.1
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: JSONEncoder().encode(settings)).discreetCard == settings.discreetCard)
        let old = try JSONDecoder().decode(DiscreetCard.self, from: Data(#"{"isOn":true,"opacity":0.1}"#.utf8))
        #expect(old.isOn && old.width == 230)
        // Saved when it meant how faint the card got at rest: it would make the card unreadable now.
        #expect(old.opacity == DiscreetCard().opacity)
    }
}
