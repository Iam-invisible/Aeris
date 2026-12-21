import Foundation
import Testing
@testable import Import

@Suite("Import dates")
struct ImportDatesTests {
    // 2023-11-14 22:13:20 UTC
    let unix: Double = 1_700_000_000

    @Test func chromiumCountsMicrosecondsFrom1601() {
        #expect(ImportDates.chromium(13_344_473_600_000_000) == Date(timeIntervalSince1970: unix))
        #expect(ImportDates.chromium(0) == Date(timeIntervalSince1970: -11_644_473_600))
    }

    @Test func firefoxCountsMicrosecondsFrom1970() {
        #expect(ImportDates.firefox(1_700_000_000_000_000) == Date(timeIntervalSince1970: unix))
    }

    @Test func safariCountsSecondsFrom2001() {
        #expect(ImportDates.safari(721_692_800) == Date(timeIntervalSince1970: unix))
        #expect(ImportDates.safari(0) == Date(timeIntervalSince1970: 978_307_200))
    }

    @Test func sqliteTimestampsAreUTC() {
        #expect(ImportDates.sqliteTimestamp("2023-11-14 22:13:20") == Date(timeIntervalSince1970: unix))
        #expect(ImportDates.sqliteTimestamp("2023-11-14 22:13:20.5") == Date(timeIntervalSince1970: unix + 0.5))
        #expect(ImportDates.sqliteTimestamp("yesterday") == nil)
    }

    @Test func onlyWebURLsAreImported() {
        #expect(WebURL.make("https://example.com/a") != nil)
        #expect(WebURL.make(" http://example.org ") != nil)
        for skipped in ["chrome://settings", "file:///tmp/a.html", "javascript:alert(1)", "about:blank", "", "https://"] {
            #expect(WebURL.make(skipped) == nil, "\(skipped)")
        }
    }

    @Test func errorsReadWell() {
        #expect(ImportError.needsFullDiskAccess(browser: "Safari").localizedDescription
            == "Aeris needs Full Disk Access to read Safari's bookmarks and history.")
        #expect(ImportError.unreadable(browser: "Brave", kind: .history).localizedDescription
            == "Couldn't read Brave's history.")
        #expect(ImportError.unreadable(browser: "Arc", kind: .tabs).localizedDescription
            == "Couldn't read Arc's open tabs.")
    }
}
