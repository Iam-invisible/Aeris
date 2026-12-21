import BrowserCore
import Foundation
import Testing

@Suite("Research tools")
struct ResearchTests {
    @Test func citationsAndChoicesStayInRange() throws {
        let url = try #require(URL(string: "https://name:secret@example.org/items?q=1#private"))
        let page = PageText(title: "[link](fake)", url: url, text: "source")
        let brief = ResearchBrief(question: "Why?", pages: [page], claims: [
            ("valid", [1, 0, 1, 4]), ("missing", []), ("outside", [9]), (" ", [1])], choice: 9)
        #expect(brief.findings.map(\.numbers) == [[1]])
        #expect(brief.recommendation == nil)
        #expect(brief.markdown.contains("[1](<https://example.org/items?q=1>)"))
        #expect(!brief.markdown.contains("secret"))
        #expect(!brief.markdown.contains("[link](fake)"))
        #expect(!brief.markdown.contains("private"))
    }

    @Test func sixSourcesGetRoomAndRelevantPassages() {
        let pages = (0..<8).map { i in
            PageText(title: "Item \(i)", url: nil, text: String(repeating: "Introduction ", count: 1500) + "Battery price $50")
        }
        let parts = ResearchBrief.excerpts(for: "What is the battery price?", pages: pages)
        #expect(parts.count == 6)
        #expect(parts.allSatisfy { $0.text.contains("Battery price $50") && $0.text.count < 930 })
        #expect(ResearchBrief.isRequest("Find the cheapest of these and pin it"))
        #expect(ResearchBrief.isRequest("Summarize these tabs"))
        #expect(!ResearchBrief.isRequest("Close these tabs"))
        #expect(!ResearchBrief.isRequest("Which laptop is best?"))
    }

    @Test func compareRevisions() {
        let diff = PageChanges(before: "One\nTwo   words\nPrice $14. Delivery Friday", after: "One\nTwo words\nPrice $12. Delivery Friday")
        #expect(diff.removed == ["Price $14"])
        #expect(diff.added == ["Price $12"])
        #expect(!diff.truncated)
        #expect(PageChanges(before: String(repeating: "Line\n", count: 601), after: "").truncated)
    }

    @Test func duplicateAndSimilarTabsAreSeparate() throws {
        let u = try #require(URL(string: "https://example.org/a"))
        let a = UUID(), b = UUID(), c = UUID()
        let title = "Annual report about coastal erosion in Canada"
        let matches = ResearchDuplicates.matches([(a, title, u), (b, title, u), (c, title, u.appendingPathComponent("b"))], selected: b)
        #expect(matches.map(\.original) == [b, b])
        #expect(matches.map(\.sameAddress) == [true, false])
    }

    @Test func workflowsAreBoundedAndRoundTrip() throws {
        let item = try #require(ResearchWorkflow(name: "Compare-price", prompt: "  Find the cheapest. "))
        #expect(item.prompt == "Find the cheapest.")
        #expect(ResearchWorkflow(name: "bad name", prompt: "hi") == nil)
        #expect(ResearchWorkflow(name: "ok", prompt: "   ") == nil)
        #expect(ResearchWorkflow(name: "ok", prompt: String(repeating: "a", count: 501)) == nil)
        let saved = try JSONEncoder().encode([item])
        let restored = try JSONDecoder().decode([ResearchWorkflow].self, from: saved)
        #expect(ResearchWorkflow.matches("?/coM", in: restored) == [item])
        #expect(ResearchWorkflow.matches("?/", in: restored) == [item])
    }

    @Test func descriptionSearchUsesDatesAndOptionalPageText() async throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Toronto"))
        let sunday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12)))
        let thursday = try #require(calendar.date(byAdding: .day, value: -3, to: sunday))
        let query = HistoryRecall("Find that website with the blue mechanical hand I was looking at last Thursday", now: sunday, calendar: calendar)
        #expect(query.terms == ["blue", "mechanical", "hand"])
        #expect(query.interval?.contains(thursday) == true)
        let db = try LibraryDatabase(url: nil)
        let first = try #require(URL(string: "https://example.org/a"))
        let second = first.appendingPathComponent("b")
        try await db.recordVisit(url: first, title: "Mechanical design", typed: false, at: thursday)
        try await db.recordVisit(url: second, title: "Other", typed: false, at: thursday)
        try await db.indexPageText(url: second, title: "Other", body: "A blue hand", at: thursday)
        try await db.recordVisit(url: first.appendingPathComponent("c"), title: "Blue hand", typed: false, at: sunday)
        let titles = try await db.recall(query, related: [], includeText: false)
        let full = try await db.recall(query, related: [], includeText: true)
        #expect(titles.map(\.url) == [first])
        #expect(full.map(\.url) == [first, second])
        let byDate = try await db.recall(HistoryRecall("today", now: sunday, calendar: calendar), related: [], includeText: false)
        #expect(byDate.count == 1)
    }
}
