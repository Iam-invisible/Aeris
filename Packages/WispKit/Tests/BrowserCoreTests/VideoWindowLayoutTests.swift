import CoreGraphics
import Foundation
import Testing
@testable import BrowserCore

/// Where Wisp's video window opens, and the setting that picks it.
@Suite("Video window layout")
struct VideoWindowLayoutTests {
    let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)

    @Test func opensInTheBottomRightCornerInTheVideosShape() {
        let frame = VideoWindowLayout.frame(video: CGSize(width: 1920, height: 1080), visibleFrame: screen)
        #expect(frame.maxX == screen.maxX - VideoWindowLayout.margin)
        #expect(frame.minY == screen.minY + VideoWindowLayout.margin)
        #expect(abs(frame.width / frame.height - 16.0 / 9.0) < 0.02)
        #expect(frame.width >= VideoWindowLayout.minWidth && frame.width <= VideoWindowLayout.maxWidth)
    }

    @Test func unknownSizeIsWidescreen() {
        #expect(abs(VideoWindowLayout.aspect(of: nil) - 16.0 / 9.0) < 0.001)
        #expect(abs(VideoWindowLayout.aspect(of: .zero) - 16.0 / 9.0) < 0.001)
    }

    @Test func oddShapesAreClamped() {
        #expect(abs(VideoWindowLayout.aspect(of: CGSize(width: 100, height: 1000)) - 9.0 / 16.0) < 0.0001)
        #expect(abs(VideoWindowLayout.aspect(of: CGSize(width: 4000, height: 100)) - 21.0 / 9.0) < 0.0001)
    }

    @Test func tallVideosFitTheScreen() {
        let small = CGRect(x: 0, y: 0, width: 800, height: 400)
        let frame = VideoWindowLayout.frame(video: CGSize(width: 1080, height: 1920), visibleFrame: small)
        #expect(frame.height <= small.height - VideoWindowLayout.margin * 2 + 1)
        #expect(small.contains(frame))
    }

    @Test func keepsTheCornerItWasLeftIn() {
        // Left near the top-left corner, 500 wide: grows from there with the new video's shape.
        let saved = CGRect(x: 30, y: 500, width: 500, height: 281)
        let frame = VideoWindowLayout.frame(video: CGSize(width: 4, height: 3), visibleFrame: screen, saved: saved)
        #expect(frame.minX == 30)
        #expect(frame.maxY == saved.maxY)
        #expect(frame.width == 500)
        #expect(abs(frame.width / frame.height - 4.0 / 3.0) < 0.02)
    }

    @Test func aFrameFromAnotherScreenIsIgnored() {
        let saved = CGRect(x: 3000, y: 200, width: 400, height: 225)
        let frame = VideoWindowLayout.frame(video: nil, visibleFrame: screen, saved: saved)
        #expect(screen.contains(frame))
        #expect(frame.maxX == screen.maxX - VideoWindowLayout.margin)
    }

    @Test func settingDefaultsToWispsWindowAndSurvivesOldSettings() throws {
        #expect(ConvenienceSettings().floatingVideo == .wisp)
        let old = try JSONDecoder().decode(ConvenienceSettings.self, from: Data(#"{"autoPictureInPicture": false}"#.utf8))
        #expect(old.floatingVideo == .wisp)
        #expect(!old.autoPictureInPicture)
        var settings = ConvenienceSettings()
        settings.floatingVideo = .macOS
        let decoded = try JSONDecoder().decode(ConvenienceSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.floatingVideo == .macOS)
    }
}
