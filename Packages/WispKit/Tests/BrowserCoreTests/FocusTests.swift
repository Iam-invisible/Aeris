import Foundation
import Testing
@testable import BrowserCore

@Suite("Focus mode")
struct FocusTests {
    private func url(_ string: String) -> URL { URL(string: string)! }
    private let start = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func durations() {
        #expect(FocusDuration.minutes25.seconds == 1500)
        #expect(FocusDuration.minutes50.seconds == 3000)
        #expect(FocusDuration.minutes90.seconds == 5400)
        #expect(FocusDuration.untilOff.seconds == nil)
        #expect(FocusDuration.minutes25.displayName == "25 minutes")
        #expect(FocusDuration.untilOff.displayName == "Until I turn it off")
    }

    @Test func timedSessionIsActiveUntilItEnds() {
        let session = FocusSession(start: start, duration: .minutes25)
        #expect(session.ends == start.addingTimeInterval(1500))
        #expect(!session.isActive(at: start.addingTimeInterval(-1)))
        #expect(session.isActive(at: start))
        #expect(session.isActive(at: start.addingTimeInterval(1499)))
        #expect(!session.isActive(at: start.addingTimeInterval(1500)))
        #expect(session.remaining(at: start.addingTimeInterval(1)) == 1499)
        #expect(session.remaining(at: start.addingTimeInterval(9999)) == 0)
    }

    @Test func openEndedSession() {
        let session = FocusSession(start: start, duration: .untilOff)
        #expect(session.ends == nil)
        #expect(session.isActive(at: start.addingTimeInterval(1_000_000)))
        #expect(session.remaining(at: start) == nil)
    }

    @Test func countdownText() {
        #expect(FocusSession.countdownText(1499) == "24:59")
        #expect(FocusSession.countdownText(1500) == "25:00")
        #expect(FocusSession.countdownText(3900) == "1:05:00")
        #expect(FocusSession.countdownText(65) == "1:05")
        #expect(FocusSession.countdownText(0.2) == "0:01")
        #expect(FocusSession.countdownText(0) == "0:00")
        #expect(FocusSession.countdownText(-5) == "0:00")
    }

    @Test func blocksSitesAndTheirSubdomains() {
        let sites: Set<String> = ["youtube.com", "news.ycombinator.com", "www.reddit.com"]
        #expect(FocusBlocklist.isBlocked(url("https://youtube.com/"), sites: sites))
        #expect(FocusBlocklist.isBlocked(url("https://www.youtube.com/watch?v=1"), sites: sites))
        #expect(FocusBlocklist.isBlocked(url("https://m.YouTube.com/"), sites: sites))
        #expect(FocusBlocklist.isBlocked(url("http://news.ycombinator.com/item?id=1"), sites: sites))
        #expect(FocusBlocklist.isBlocked(url("https://old.reddit.com/"), sites: sites))
        #expect(!FocusBlocklist.isBlocked(url("https://ycombinator.com/"), sites: sites))
        #expect(!FocusBlocklist.isBlocked(url("https://notyoutube.com/"), sites: sites))
        #expect(!FocusBlocklist.isBlocked(url("https://youtube.com.example.org/"), sites: sites))
        #expect(!FocusBlocklist.isBlocked(url("file:///youtube.com"), sites: sites))
        #expect(!FocusBlocklist.isBlocked(url("https://youtube.com/"), sites: []))
    }

    @Test func normalizesTypedSites() {
        #expect(FocusBlocklist.normalizedSite("https://www.YouTube.com/watch?v=1") == "youtube.com")
        #expect(FocusBlocklist.normalizedSite("youtube.com") == "youtube.com")
        #expect(FocusBlocklist.normalizedSite(" Reddit.com/ ") == "reddit.com")
        #expect(FocusBlocklist.normalizedSite("news.ycombinator.com") == "news.ycombinator.com")
        #expect(FocusBlocklist.normalizedSite("localhost") == "localhost")
        #expect(FocusBlocklist.normalizedSite("youtube") == nil)
        #expect(FocusBlocklist.normalizedSite("") == nil)
        #expect(FocusBlocklist.normalizedSite("   ") == nil)
        #expect(FocusBlocklist.normalizedSite("you tube.com") == nil)
        #expect(FocusBlocklist.suggested.allSatisfy { FocusBlocklist.normalizedSite($0) == $0 })
    }
}
