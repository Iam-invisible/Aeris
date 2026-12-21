import CoreGraphics
import Foundation
import Testing
@testable import Shell

struct IntroCanvasTests {
    @Test @MainActor func centeredInsideTheUsableDesktop() {
        for screen in [CGRect(x: 0, y: 70, width: 1280, height: 685),
                       CGRect(x: -1680, y: -300, width: 1680, height: 975),
                       CGRect(x: 1680, y: 0, width: 3440, height: 1410),
                       CGRect(x: 0, y: 1100, width: 1080, height: 1850)] {
            let frame = IntroCanvas.frame(in: screen)
            #expect(screen.insetBy(dx: screen.width * 0.01, dy: screen.height * 0.01).contains(frame))
            #expect(abs(frame.midX - screen.midX) <= 0.5)
            #expect(abs(frame.midY - screen.midY) <= 0.5)
            #expect(frame.width >= min(screen.width, screen.height * 16 / 9) * 0.96)
            #expect(frame.width <= frame.height * 16 / 9 + 2)
        }
    }

    @Test func sharpCenterAndBlurBeforeTransparency() throws {
        let mist = IntroMist(size: CGSize(width: 1600, height: 1000))
        let opacity = try #require(mist.opacity)
        let blur = try #require(mist.blur)
        let alpha = try #require(opacity.dataProvider?.data) as Data
        let fine = try #require(mist.soft?.dataProvider?.data) as Data
        let haze = try #require(blur.dataProvider?.data) as Data
        let w = opacity.width, h = opacity.height
        func index(_ x: Int, _ y: Int) -> Int { y * opacity.bytesPerRow + 4 * x + 3 }
        let center = index(w / 2, h / 2)
        #expect(alpha[center] == 255 && fine[center] == 0 && haze[center] == 0)
        for x in 0..<w {
            #expect(alpha[index(x, 0)] == 0 && alpha[index(x, h - 1)] == 0)
        }
        for y in 0..<h {
            #expect(alpha[index(0, y)] == 0 && alpha[index(w - 1, y)] == 0)
        }
        // A broad, even fade, measured at the same distance from the left and top.
        let side = index(21, h / 2)
        let top = index(w / 2, 21)
        #expect((120...135).contains(Int(alpha[side])))
        #expect(abs(Int(alpha[side]) - Int(alpha[top])) <= 1)
        #expect(fine[side] == 255 && haze[side] > 100)
        #expect(fine[index(38, h / 2)] > 0 && haze[index(38, h / 2)] == 0)
        for x in 1..<(w / 2) {
            let here = index(x, h / 2), previous = index(x - 1, h / 2)
            #expect(alpha[here] >= alpha[previous])
            #expect(haze[here] <= haze[previous])
            #expect(alpha[here] == alpha[index(w - 1 - x, h / 2)])
            #expect(alpha[here] == alpha[index(x, h / 3)])
        }
    }
}
