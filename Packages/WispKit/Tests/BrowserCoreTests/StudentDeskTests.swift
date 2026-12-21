import BrowserCore
import Foundation
import Testing

@Suite("Student Desk")
struct StudentDeskTests {
    @Test func plannerKeepsAssignmentsAndQuotesSeparate() throws {
        var planner = StudentPlanner()
        var essay = StudentAssignment(title: "Essay", course: "History", due: .now)
        let url = try #require(URL(string: "https://user:pass@example.org/essay?edition=2#title"))
        let source = CitationSource(title: "An article", authors: [PersonName(given: "J.", family: "Author")],
                                    siteName: "Journal", published: CitationDate(year: 2024), accessed: .now, url: url)
        essay.collect(source, quote: "First excerpt")
        essay.collect(source, quote: "First excerpt")
        essay.collect(source, quote: "Second excerpt")
        essay.collect(CitationSource(title: "File", accessed: .now, url: URL(filePath: "/test")))
        #expect(essay.readings.count == 1)
        #expect(essay.readings.first?.quotes == ["First excerpt", "Second excerpt"])
        #expect(essay.readings.first?.source.url.absoluteString == "https://example.org/essay?edition=2")
        #expect(essay.readings.first?.matches(url) == true)
        #expect(essay.readings.first?.matches(URL(string: "https://example.org/essay?edition=3")) == false)
        #expect(essay.readings.first?.matches(URL(string: "https://example.org/essay?edition=2#/other")) == false)
        planner.add(essay)
        let next = StudentAssignment(title: "Lab")
        planner.add(next)
        let restored = try JSONDecoder().decode(StudentPlanner.self, from: JSONEncoder().encode(planner))
        #expect(restored == planner)
        #expect(restored.assignments.last?.readings.isEmpty == true)
        planner.remove(next.id)
        #expect(planner.selected == essay.id)
    }

    @Test func deadlineSortAndCompletion() {
        var first = StudentAssignment(title: "First", due: .distantPast)
        let later = StudentAssignment(title: "Later", due: .now)
        let undated = StudentAssignment(title: "Later still")
        #expect(StudentAssignment.dashboard([undated, later, first]).first == first)
        first.percent = 100
        #expect(StudentAssignment.dashboard([undated, later, first]) == [later, undated, first])
    }

    @Test func bibliographyDeduplicatesDOIsAndOrdersEntries() throws {
        var report = StudentAssignment(title: "Report")
        for (i, title) in ["Zinc", "Argon", "Other edition"].enumerated() {
            let url = try #require(URL(string: "https://example.org/article/\(i)"))
            report.collect(CitationSource(title: title, accessed: .now, url: url, doi: i == 1 ? nil : "10.1000/XYZ"))
        }
        for style in CitationStyle.allCases {
            let entries = report.bibliography(style)
            #expect(entries.count == 2)
            #expect(entries.first?.plain.contains("Argon") == true)
            #expect(entries.last?.plain.contains("doi.org") == true)
        }
    }

    @Test func connectionsReflectSharedSourcesAndDueCards() throws {
        let url = try #require(URL(string: "https://example.org/cells"))
        let card = Flashcard(front: "Mitochondria", back: "Cells produce energy here.", sourceURL: url, created: .now)
        let library = IdeaLibrary(cards: [card], explained: [
            ExplainedIdea(term: "Ribosomes", meaning: "Protein synthesis", title: "Cells", url: url, date: .now),
            ExplainedIdea(term: "Electrons", meaning: "Charge", title: "Other", url: nil, date: .now)])
        let center = try #require(library.ideas["mitochondria"])
        let links = StudyConnections(center: center, ideas: Array(library.ideas.values))
        #expect(links.pages == [url])
        #expect(links.related.map(\.name) == ["Ribosomes"])
        #expect(StudyConnections.matchingCard(center, due: [card]) == card)
        #expect(StudyConnections.matchingCard(center, due: []) == nil)
    }

    @Test func mathAndImplicitMultiplication() throws {
        #expect(try StudyExpression("y = −x² + 3x − 1").value(at: 2) == 1)
        #expect(try StudyExpression("f(x)=2(x+1)(x-1)").value(at: 3) == 16)
        #expect(try StudyExpression("2^3^2").value(at: 0) == 512)
        #expect(try StudyExpression("sqrt(3² + 4²)").value(at: 0) == 5)
        #expect(try StudyExpression("sin(π/2)").value(at: 0) == 1)
        #expect(try StudyExpression("x^-2").value(at: 2) == 0.25)
        #expect(try StudyExpression("1/x").value(at: 0) == nil)
        #expect(try StudyExpression("sqrt(-1)").value(at: 0) == nil)
        for input in ["", "x+", "sin(", "2.1.3", "a = b", "1=2=3", "System()", String(repeating: "x", count: 257)] {
            #expect(throws: StudyExpression.Failure.self) { try StudyExpression(input) }
        }
    }

    @Test func workedSolutions() throws {
        let line = try StudyExpression("2x + 5 = 17")
        #expect(line.value(at: 6) == line.value(at: 6, other: true))
        #expect(line.steps(at: 2).last == "x = 6")
        #expect(try StudyExpression("x²-5x+6=0").steps(at: 0).last == "x = 3 or 2")
        #expect(try StudyExpression("x²+1=0").steps(at: 0).last?.contains("no real roots") == true)
        #expect(try StudyExpression("x+1=x+2").steps(at: 0).last?.contains("No solution") == true)
        #expect(try StudyExpression("2x=2x").steps(at: 0).last?.contains("every x") == true)
        #expect(try StudyExpression("1/x = x").steps(at: 0).last?.contains("intersect") == true)
    }
}
