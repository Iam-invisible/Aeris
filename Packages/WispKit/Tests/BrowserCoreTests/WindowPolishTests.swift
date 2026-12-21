import BrowserCore
import Foundation
import Testing

@Suite("Window and start page")
struct WindowPolishTests {
    @Test func preferenceMigrationAndOrdering() throws {
        var settings = try JSONDecoder().decode(BrowserSettings.self, from: Data("{}".utf8))
        #expect(settings.polish == WindowPolish())
        settings.polish.widgets = [.calendar, .weather, .tasks]
        settings.polish.moveWidget(.calendar, to: .tasks)
        #expect(settings.polish.widgets == [.weather, .tasks, .calendar])
        settings.polish.moveWidget(.recent, to: .weather)
        settings.polish.hiddenSections.insert(.player)
        settings.polish.controls.swapAt(0, 2)
        settings.polish.wallpaper = UUID()
        let data = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(BrowserSettings.self, from: data).polish == settings.polish)
    }

    @Test func wideningNeverShrinksOrCrowdsTheWindow() {
        #expect(WindowPolish.expandedWidth(saved: 300, window: 640) == 300)
        #expect(WindowPolish.expandedWidth(saved: 380, window: 1600) == 420)
        #expect(WindowPolish.expandedWidth(saved: 248, window: 1200) == 356)
    }

    @Test func islandsKeepOrderAndRespectFoldersAndPublicSuffixes() {
        let ids = (0..<6).map { _ in UUID() }
        var items = ids.map { TabListItem.entry(.single($0)) }
        items.insert(.folder(TabFolder(), children: []), at: 2)
        let hosts = ["example.org", "docs.example.org", "example.org", "a.github.io", "b.github.io", "b.github.io"]
        let urls = Dictionary(uniqueKeysWithValues: zip(ids, hosts).map { ($0, URL(string: "https://" + $1)!) })
        let groups = TabIsland.group(items, urls: urls)
        #expect(groups.map { $0.items.count } == [2, 1, 1, 1, 2])
        #expect(groups.flatMap(\.items) == items)
        #expect(TabIsland.group(items, urls: [:]).count == items.count)
    }

    @Test func recurringTaskRollsOverAtMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        var check = DailyCheck("Read")
        let now = Date(timeIntervalSince1970: 86399)
        #expect(!check.isDone(on: now, calendar: calendar))
        check.completed = now
        #expect(check.isDone(on: now, calendar: calendar))
        #expect(!check.isDone(on: now.addingTimeInterval(1), calendar: calendar))
    }
}
