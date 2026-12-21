import Testing
@testable import BrowserCore

@Suite("Assistant answer blocks")
struct AnswerBlocksTests {
    @Test func plainTextIsOneParagraph() {
        #expect(AnswerBlocks.parse("A web browser is an app.") == [.paragraph("A web browser is an app.")])
    }

    @Test func wrappedLinesJoinAndBlankLinesSplit() {
        let text = "First line\nstill first.\n\nSecond."
        #expect(AnswerBlocks.parse(text) == [.paragraph("First line still first."), .paragraph("Second.")])
    }

    @Test func bulletsInEveryStyle() {
        let text = "- One\n* Two\n• Three\n  - Nested"
        #expect(AnswerBlocks.parse(text) == [
            .bullet("One", depth: 0), .bullet("Two", depth: 0), .bullet("Three", depth: 0),
            .bullet("Nested", depth: 1),
        ])
    }

    @Test func numberedKeepsTheModelsNumbers() {
        #expect(AnswerBlocks.parse("1. Open it\n2) Click\n10. Done") == [
            .numbered(1, "Open it"), .numbered(2, "Click"), .numbered(10, "Done"),
        ])
    }

    @Test func yearsAndPricesAreNotNumberedItems() {
        #expect(AnswerBlocks.parse("2026 was busy.") == [.paragraph("2026 was busy.")])
        #expect(AnswerBlocks.parse("3.5 GB of memory") == [.paragraph("3.5 GB of memory")])
    }

    @Test func headings() {
        #expect(AnswerBlocks.parse("## Summary\nText") == [.heading("Summary"), .paragraph("Text")])
        #expect(AnswerBlocks.parse("**Pros:**\n- Fast") == [.heading("Pros"), .bullet("Fast", depth: 0)])
        #expect(AnswerBlocks.parse("Key points:\n- A") == [.heading("Key points"), .bullet("A", depth: 0)])
    }

    @Test func boldInsideAParagraphStaysAParagraph() {
        #expect(AnswerBlocks.parse("**Safari** is second.") == [.paragraph("**Safari** is second.")])
        #expect(AnswerBlocks.parse("**A** and **B**") == [.paragraph("**A** and **B**")])
    }

    @Test func longSentenceEndingInColonIsNotAHeading() {
        let text = "Here is what the page says about browsers and their history:"
        #expect(AnswerBlocks.parse(text) == [.paragraph(text)])
    }

    @Test func quotesMerge() {
        #expect(AnswerBlocks.parse("> One\n> two") == [.quote("One two")])
    }

    @Test func codeBlocksKeepLinesAndStayOpenWhileStreaming() {
        #expect(AnswerBlocks.parse("```swift\nlet a = 1\n  let b = 2\n```\nAfter") == [
            .code("let a = 1\n  let b = 2"), .paragraph("After"),
        ])
        #expect(AnswerBlocks.parse("Look:\n```\nhalf") == [.heading("Look"), .code("half")])
    }

    @Test func dividers() {
        #expect(AnswerBlocks.parse("A\n---\nB") == [.paragraph("A"), .divider, .paragraph("B")])
    }

    @Test func halfWrittenLinesStaySensible() {
        #expect(AnswerBlocks.parse("- One\n- Tw") == [.bullet("One", depth: 0), .bullet("Tw", depth: 0)])
        #expect(AnswerBlocks.parse("#") == [.paragraph("#")])
        #expect(AnswerBlocks.parse("") == [])
    }
}

@Suite("Assistant answer inline styles")
struct AnswerInlineRunTests {
    @Test func plainText() {
        #expect(AnswerBlocks.inlineRuns("Just text") == [AnswerInlineRun("Just text")])
    }

    @Test func boldItalicAndCode() {
        #expect(AnswerBlocks.inlineRuns("A **bold** and *soft* `x*y`") == [
            AnswerInlineRun("A "), AnswerInlineRun("bold", bold: true), AnswerInlineRun(" and "),
            AnswerInlineRun("soft", italic: true), AnswerInlineRun(" "), AnswerInlineRun("x*y", code: true),
        ])
    }

    @Test func midWordMarkersAreText() {
        #expect(AnswerBlocks.inlineRuns("snake_case and 2*3") == [AnswerInlineRun("snake_case and 2*3")])
    }

    @Test func openMarkerStylesTheRest() {
        #expect(AnswerBlocks.inlineRuns("Half **writ") == [AnswerInlineRun("Half "), AnswerInlineRun("writ", bold: true)])
    }
}
