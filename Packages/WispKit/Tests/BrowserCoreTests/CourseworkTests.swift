import Foundation
import Testing
@testable import BrowserCore

@Suite("Cite this page and due dates")
struct CourseworkTests {
    var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }()

    func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: Citations

    var webPage: CitationSource {
        CitationSource(title: "How Plants Make Food", authors: [PersonName(given: "Jane Q.", family: "Doe"),
                                                                 PersonName(given: "John", family: "Smith")],
                       siteName: "Science Daily", published: CitationDate(year: 2024, month: 3, day: 5),
                       accessed: date(2026, 11, 30), url: URL(string: "https://www.sciencedaily.com/plants/")!)
    }

    @Test func apaWebPage() {
        let text = CitationFormatter.format(webPage, style: .apa, calendar: calendar)
        #expect(text.plain == "Doe, J. Q., & Smith, J. (2024, March 5). How Plants Make Food. Science Daily. https://www.sciencedaily.com/plants/")
        #expect(text.html.contains("<i>How Plants Make Food</i>"))
    }

    @Test func mlaWebPage() {
        let text = CitationFormatter.format(webPage, style: .mla, calendar: calendar)
        #expect(text.plain == "Doe, Jane Q., and John Smith. \u{201C}How Plants Make Food.\u{201D} Science Daily, 5 Mar. 2024, www.sciencedaily.com/plants.")
        #expect(text.html.contains("<i>Science Daily</i>"))
    }

    @Test func chicagoWebPage() {
        let text = CitationFormatter.format(webPage, style: .chicago, calendar: calendar)
        #expect(text.plain == "Doe, Jane Q., and John Smith. \u{201C}How Plants Make Food.\u{201D} Science Daily. March 5, 2024. https://www.sciencedaily.com/plants/.")
    }

    @Test func noAuthorOrDateUsesTitleFirstAndAccessDate() {
        let source = CitationSource(title: "Style Guide", siteName: "Example", accessed: date(2026, 11, 30),
                                    url: URL(string: "https://example.com/guide")!)
        #expect(CitationFormatter.format(source, style: .apa, calendar: calendar).plain
                == "Style Guide. (n.d.). Example. https://example.com/guide")
        #expect(CitationFormatter.format(source, style: .mla, calendar: calendar).plain
                == "\u{201C}Style Guide.\u{201D} Example, example.com/guide. Accessed 30 Nov. 2026.")
        #expect(CitationFormatter.format(source, style: .chicago, calendar: calendar).plain
                == "\u{201C}Style Guide.\u{201D} Example. Accessed November 30, 2026. https://example.com/guide.")
    }

    @Test func journalArticleUsesDOI() {
        let source = CitationSource(title: "Leaf Growth", authors: [PersonName(given: "Ana", family: "Lopez")],
                                    published: CitationDate(year: 2021), accessed: date(2026, 1, 1),
                                    url: URL(string: "https://journal.example/a/1")!, journal: "Plant Biology",
                                    volume: "12", issue: "3", pages: "45-67", doi: "10.1000/xyz123")
        let apa = CitationFormatter.format(source, style: .apa, calendar: calendar)
        #expect(apa.plain == "Lopez, A. (2021). Leaf Growth. Plant Biology, 12(3), 45-67. https://doi.org/10.1000/xyz123")
        #expect(apa.html.contains("<i>Plant Biology</i>, <i>12</i>(3)"))
    }

    @Test func namesParse() {
        #expect(PersonName.parse("Doe, Jane") == PersonName(given: "Jane", family: "Doe"))
        #expect(PersonName.parse("By Jane Doe") == PersonName(given: "Jane", family: "Doe"))
        #expect(PersonName.parse("Ludwig van Beethoven")?.family.hasSuffix("Beethoven") == true)
        #expect(PersonName.parse("")  == nil)
    }

    @Test func metadataPrefersScholarTagsThenJSONLD() {
        let scholar = PageMetadata(meta: ["citation_title": ["Leaf Growth"], "citation_author": ["Lopez, Ana"],
                                          "citation_publication_date": ["2021/05/02"], "citation_journal_title": ["Plant Biology"],
                                          "og:title": ["Ignored"]],
                                   title: "Leaf Growth | Plant Biology", url: URL(string: "https://journal.example/a/1")!)
        let source = CitationMetadata.source(from: scholar, accessed: date(2026, 1, 1))
        #expect(source.title == "Leaf Growth")
        #expect(source.authors == [PersonName(given: "Ana", family: "Lopez")])
        #expect(source.published == CitationDate(year: 2021, month: 5, day: 2))
        #expect(source.journal == "Plant Biology")

        let jsonLD = """
        {"@context":"https://schema.org","@type":"NewsArticle","headline":"Rain Returns",
         "author":[{"@type":"Person","name":"Sam Lee"}],"datePublished":"2025-07-04T10:00:00Z",
         "publisher":{"@type":"Organization","name":"The Daily"}}
        """
        let news = PageMetadata(jsonLD: [jsonLD], title: "Rain Returns - The Daily",
                                url: URL(string: "https://daily.example/rain")!)
        let article = CitationMetadata.source(from: news, accessed: date(2026, 1, 1))
        #expect(article.title == "Rain Returns")
        #expect(article.authors == [PersonName(given: "Sam", family: "Lee")])
        #expect(article.published?.year == 2025)
    }

    @Test func wikipediaHasNoAuthorAndUsesTheLastEdit() {
        let jsonLD = """
        {"@context":"https://schema.org","@type":"Article","name":"Photosynthesis",
         "headline":"biological process to convert light into chemical energy",
         "author":{"@type":"Organization","name":"Contributors to Wikimedia projects"},
         "publisher":{"@type":"Organization","name":"Wikimedia Foundation, Inc."},
         "datePublished":"2001-11-02T08:52:18Z","dateModified":"2026-11-20T10:00:00Z"}
        """
        let page = PageMetadata(meta: ["og:title": ["Photosynthesis - Wikipedia"]], jsonLD: [jsonLD],
                                title: "Photosynthesis - Wikipedia",
                                url: URL(string: "https://en.wikipedia.org/wiki/Photosynthesis")!)
        let source = CitationMetadata.source(from: page, accessed: date(2026, 12, 1))
        #expect(source.authors.isEmpty)
        #expect(source.published == CitationDate(year: 2026, month: 11, day: 20))
        #expect(CitationFormatter.format(source, style: .apa, calendar: calendar).plain
                == "Photosynthesis. (2026, November 20). Wikipedia. https://en.wikipedia.org/wiki/Photosynthesis")
    }

    @Test func organisationAuthorsAreCitedAsWritten() {
        let jsonLD = """
        {"@type":"Report","headline":"Water Report","author":{"@type":"Organization","name":"World Health Organization"}}
        """
        let page = PageMetadata(jsonLD: [jsonLD], title: "Water Report", url: URL(string: "https://who.example/water")!)
        let source = CitationMetadata.source(from: page, accessed: date(2026, 12, 1))
        #expect(source.authors == [PersonName(given: "", family: "World Health Organization")])
        #expect(CitationFormatter.format(source, style: .apa, calendar: calendar).plain.hasPrefix("World Health Organization. (n.d.)."))
    }

    // MARK: Due dates

    @Test func findsAssignmentsWithDatesAndTimes() {
        let now = date(2026, 9, 1, 9)
        let page = """
        Course schedule
        Essay 1: Personal narrative — Due Sep 12 at 11:59pm
        Lab report due 9/15
        Problem Set 3 Due: Friday, September 18, 5:00 PM
        Reading: Chapter 4 (no due date)
        Final project due December 4
        """
        let items = DueDateParser.items(in: page, now: now, calendar: calendar)
        #expect(items.map(\.title) == ["Essay 1: Personal narrative", "Lab report", "Problem Set 3", "Final project"])
        #expect(items[0].due == date(2026, 9, 12, 23, 59))
        #expect(items[0].hasTime)
        #expect(items[1].due == date(2026, 9, 15, 23, 59))
        #expect(!items[1].hasTime)
        #expect(items[2].due == date(2026, 9, 18, 17, 0))
        #expect(items[3].due == date(2026, 12, 4, 23, 59))
    }

    @Test func datesEarlierInTheYearRollToNextYear() {
        let now = date(2026, 12, 10)
        let items = DueDateParser.items(in: "Midterm paper due Jan 20", now: now, calendar: calendar)
        #expect(items.first?.due == date(2027, 1, 20, 23, 59))
    }

    @Test func pastDueAndPlainDatesAreSkipped() {
        let now = date(2026, 9, 20)
        let page = """
        Posted September 2, 2026
        Quiz 1 due Sep 10
        Quiz 2 due Sep 25
        """
        let items = DueDateParser.items(in: page, now: now, calendar: calendar)
        #expect(items.map(\.title) == ["Quiz 2"])
    }

    @Test func coursePagesAreRecognised() {
        #expect(DueDatePages.isCoursePage(url: URL(string: "https://school.instructure.com/courses/1/assignments")!, title: ""))
        #expect(DueDatePages.isCoursePage(url: URL(string: "https://classroom.google.com/c/abc")!, title: ""))
        #expect(DueDatePages.isCoursePage(url: URL(string: "https://prof.example.edu/bio101")!, title: "BIO 101 Syllabus"))
        #expect(!DueDatePages.isCoursePage(url: URL(string: "https://news.example.com/")!, title: "Today's news"))
    }

    @Test func countdownAndNextInList() {
        let now = date(2026, 9, 1, 9)
        let soon = DueDateItem(title: "Essay", due: date(2026, 9, 4, 23, 59), hasTime: false)
        let later = DueDateItem(title: "Final", due: date(2026, 12, 1), hasTime: false)
        #expect(soon.countdown(now: now, calendar: calendar) == "in 3 days")
        #expect(DueDateItem(title: "x", due: date(2026, 9, 2, 9), hasTime: true).countdown(now: now, calendar: calendar) == "tomorrow")
        #expect(DueDateItem(title: "x", due: date(2026, 9, 1, 8), hasTime: true).countdown(now: now, calendar: calendar) == "overdue")
        var list = DueDateList()
        list.add(later)
        list.add(soon)
        list.add(soon)
        #expect(list.items.count == 2)
        #expect(list.next(now: now) == soon)
        #expect(list.next(now: date(2026, 9, 10)) == nil) // the final is more than two weeks away
        list.prune(now: date(2026, 9, 10))
        #expect(list.items == [later])
    }
}
