import Foundation
import Testing
@testable import BrowserCore

@Suite("Assistant logic")
struct AssistantLogicTests {
    // MARK: Status

    @Test func statusMessages() {
        #expect(AssistantStatus.available.isAvailable)
        #expect(AssistantStatus.available.message == nil)
        let others: [AssistantStatus] = [.needsNewerMacOS, .deviceNotEligible, .appleIntelligenceOff, .modelNotReady, .unavailable]
        for status in others {
            #expect(!status.isAvailable)
            let message = status.message
            #expect(message?.hasSuffix(".") == true)
            #expect(message?.first?.isUppercase == true)
        }
        #expect(AssistantStatus.needsNewerMacOS.message == "The assistant needs macOS 26 or later.")
        #expect(AssistantStatus.appleIntelligenceOff.message == "Turn on Apple Intelligence in System Settings to use the assistant.")
    }

    // MARK: Chunking

    @Test func normalizesWhitespace() {
        let text = "  Hello \t  world  \r\n\r\n\r\n\n  Second\tparagraph  \nline two  \n\n"
        #expect(TextChunker.chunks(text, maxCharacters: 1_000, maxChunks: 5) == ["Hello world\n\nSecond paragraph\nline two"])
        #expect(TextChunker.chunks("   \n\n \t ", maxCharacters: 100, maxChunks: 5) == [])
        #expect(TextChunker.chunks("", maxCharacters: 100, maxChunks: 5) == [])
        #expect(TextChunker.chunks("Hi", maxCharacters: 0, maxChunks: 5) == [])
        #expect(TextChunker.chunks("Hi", maxCharacters: 10, maxChunks: 0) == [])
    }

    @Test func packsParagraphs() {
        let text = "Aaaa aaaa.\n\nBbbb bbbb.\n\nCccc cccc."
        // Each paragraph is 10 characters; two fit with the "\n\n" separator in 22.
        #expect(TextChunker.chunks(text, maxCharacters: 22, maxChunks: 10) == ["Aaaa aaaa.\n\nBbbb bbbb.", "Cccc cccc."])
        #expect(TextChunker.chunks(text, maxCharacters: 12, maxChunks: 10) == ["Aaaa aaaa.", "Bbbb bbbb.", "Cccc cccc."])
        #expect(TextChunker.chunks(text, maxCharacters: 12, maxChunks: 2) == ["Aaaa aaaa.", "Bbbb bbbb."])
    }

    @Test func splitsLongParagraphsAtSentences() {
        let text = "One two three. Four five six? Seven eight nine! Ten。Eleven"
        let chunks = TextChunker.chunks(text, maxCharacters: 30, maxChunks: 10)
        #expect(chunks == ["One two three. Four five six?", "Seven eight nine! Ten。 Eleven"])
        #expect(chunks.allSatisfy { $0.count <= 30 })
        // A decimal point isn't a sentence end.
        #expect(TextChunker.sentences("Pi is 3.14 today. Yes") == ["Pi is 3.14 today.", "Yes"])
    }

    @Test func hardCutsAsLastResort() {
        let word = String(repeating: "x", count: 25)
        let chunks = TextChunker.chunks(word, maxCharacters: 10, maxChunks: 10)
        #expect(chunks == ["xxxxxxxxxx", "xxxxxxxxxx", "xxxxx"])
        let words = "alpha beta gamma delta epsilon zeta"
        let cut = TextChunker.chunks(words, maxCharacters: 12, maxChunks: 10)
        #expect(cut.allSatisfy { $0.count <= 12 && !$0.isEmpty })
        #expect(cut.joined(separator: " ") == words)
    }

    @Test func chunksRespectLimitsOnLongText() {
        let paragraph = (1...40).map { "Sentence number \($0) is here." }.joined(separator: " ")
        let text = Array(repeating: paragraph, count: 20).joined(separator: "\n\n")
        let chunks = TextChunker.chunks(text, maxCharacters: 500, maxChunks: 7)
        #expect(chunks.count == 7)
        #expect(chunks.allSatisfy { $0.count <= 500 && !$0.isEmpty })
    }

    // MARK: Prompts

    @Test func pageInstructionsIncludeThePage() {
        let page = PageText(title: "Swift news", url: URL(string: "https://example.com/swift"), text: "Swift 7 is out.")
        let prompt = AssistantPrompts.pageInstructions(for: page)
        #expect(prompt.hasPrefix(AssistantPrompts.generalInstructions))
        #expect(prompt.contains("Answer questions about this page"))
        #expect(prompt.contains("Swift news"))
        #expect(prompt.contains("https://example.com/swift"))
        #expect(prompt.hasSuffix("Swift 7 is out."))
        #expect(!prompt.contains("…"))
    }

    @Test func pageTextIsCutToBudget() {
        let text = Array(repeating: "word", count: 5_000).joined(separator: " ")
        let prompt = AssistantPrompts.pageInstructions(for: PageText(title: "", url: nil, text: text))
        #expect(prompt.hasSuffix("word…"))
        #expect(!prompt.contains("Address:"))
        #expect(!prompt.contains("Title:"))
        let cut = AssistantPrompts.truncated(text, to: AssistantPrompts.pageTextBudget)
        #expect(cut.count <= AssistantPrompts.pageTextBudget + 1)
        #expect(AssistantPrompts.truncated("hello world", to: 8) == "hello…")
        #expect(AssistantPrompts.truncated("abcdefghij", to: 4) == "abcd…")
        #expect(AssistantPrompts.truncated("short", to: 8) == "short")
    }

    @Test func otherPrompts() {
        #expect(AssistantPrompts.summaryPrompt.contains("3 to 5"))
        let chunk = AssistantPrompts.chunkSummaryPrompt("Body text", part: 2, of: 5)
        #expect(chunk.contains("part 2 of 5"))
        #expect(chunk.hasSuffix("Body text"))
        let combined = AssistantPrompts.combineSummariesPrompt(["• A", "• B"])
        #expect(combined.contains("Part 1:\n• A"))
        #expect(combined.contains("Part 2:\n• B"))
        #expect(AssistantPrompts.tidyInstructions.contains("sentence case"))

        let tidy = AssistantPrompts.tidyPrompt(tabs: [(1, "Swift\nForums", "forums.swift.org"), (3, "", ""), (4, "Docs", "example.com")])
        #expect(tidy.contains("1. Swift Forums — forums.swift.org"))
        #expect(tidy.contains("\n3. Untitled\n"))
        #expect(tidy.hasSuffix("4. Docs — example.com"))

        let naming = AssistantPrompts.downloadNamePrompt(filename: "a1b2c3d4.pdf", pageTitle: "Tax forms", host: "gov.example")
        #expect(naming.contains("a1b2c3d4.pdf"))
        #expect(naming.contains("Tax forms"))
        #expect(naming.contains("gov.example"))
        #expect(naming.contains("without the file extension"))
        let bare = AssistantPrompts.downloadNamePrompt(filename: "x.pdf", pageTitle: nil, host: " ")
        #expect(!bare.contains("Website:"))
        #expect(!bare.contains("page:"))
    }

    // MARK: Tidy plan

    @Test func tidyPlanCleansModelOutput() {
        let ids = (0..<6).map { _ in UUID() }
        let plan = TidyPlan.make(
            groups: [("  \"news\" ", [1, 3, 3, 99, 0, -1]),
                     ("Shopping", [3, 2]),       // 3 already taken
                     ("NEWS", [4]),              // merges into "News"
                     ("Empty", [7, 1]),          // nothing valid left → dropped
                     ("   ", [5])],              // no name → dropped, tab 5 ends up in Other
            finished: [6, 2, 2, 42],
            tabIDs: ids)
        #expect(plan.groups.map(\.name) == ["News", "Shopping", "Other"])
        #expect(plan.groups[0].tabIDs == [ids[0], ids[2], ids[3]])
        #expect(plan.groups[1].tabIDs == [ids[1]])
        #expect(plan.groups[2].tabIDs == [ids[4], ids[5]])
        #expect(plan.order == [ids[0], ids[2], ids[3], ids[1], ids[4], ids[5]])
        #expect(Set(plan.order) == Set(ids))
        #expect(plan.finishedTabIDs == [ids[1], ids[5]])
        #expect(plan.groups[0].id == "News")
    }

    @Test func tidyPlanWithNoGroupsKeepsOrder() {
        let ids = (0..<3).map { _ in UUID() }
        let plan = TidyPlan.make(groups: [("Nothing", [9])], finished: [1], tabIDs: ids)
        #expect(plan.groups.isEmpty)
        #expect(plan.order == ids)
        #expect(plan.finishedTabIDs == [ids[0]])
        let empty = TidyPlan.make(groups: [("A", [1])], finished: [1], tabIDs: [])
        #expect(empty == TidyPlan(groups: [], finishedTabIDs: [], order: []))
    }

    @Test func tidyPlanNoOtherWhenEverythingGrouped() {
        let ids = (0..<2).map { _ in UUID() }
        let plan = TidyPlan.make(groups: [("Work", [2, 1])], finished: [], tabIDs: ids)
        #expect(plan.groups == [TidyGroup(name: "Work", tabIDs: [ids[1], ids[0]])])
        #expect(plan.order == [ids[1], ids[0]])
    }

    @Test func tidyPlanReusesModelsOtherGroup() {
        let ids = (0..<4).map { _ in UUID() }
        let plan = TidyPlan.make(groups: [("other", [1]), ("Work", [2])], finished: [], tabIDs: ids)
        #expect(plan.groups.map(\.name) == ["Work", "Other"])
        #expect(plan.groups[1].tabIDs == [ids[0], ids[2], ids[3]])
    }

    @Test func tidyGroupNames() {
        #expect(TidyPlan.cleanedName("“travel plans”") == "Travel plans")
        #expect(TidyPlan.cleanedName("'recipes'") == "Recipes")
        #expect(TidyPlan.cleanedName("  iOS  development ") == "IOS development")
        #expect(TidyPlan.cleanedName("\"\"") == "")
        let long = TidyPlan.cleanedName("research about the history of very long group names")
        #expect(long.count <= 30)
        #expect(long == "Research about the history of")
        #expect(TidyPlan.cleanedName(String(repeating: "a", count: 40)).count == 30)
    }

    // MARK: Download naming

    @Test func machineMadeNames() {
        let machine = [
            "3F2504E0-4F89-11D3-9A0C-0305E82C3301.pdf", "a3f9c2e1.pdf", "0123456789abcdef", "20261129_143022.jpg",
            "123456.pdf", "download.zip", "Download (1).zip", "file_3.txt", "document-12.docx", "untitled.txt",
            "attachment.pdf", "export.csv", "image.png", "img.png", "scan 2.pdf", "IMG_1234.JPG", "DSC01234.jpg",
            "PXL_20261129_123456789.jpg", "IMG_1234 (1).jpg", "",
        ]
        for name in machine { #expect(DownloadNaming.looksMachineMade(name), "\(name)") }
        let human = [
            "Quarterly report 2026.pdf", "Invoice 123456.pdf", "resume.pdf", "defaced.png", "Tax return.pdf",
            "Download speed test results.pdf", "Imagery.png", "budget-2026.xlsx",
        ]
        for name in human { #expect(!DownloadNaming.looksMachineMade(name), "\(name)") }
    }

    @Test func sanitizesSuggestions() {
        #expect(DownloadNaming.sanitized("\"Tax return 2025\"", original: "a3f9c2e1.pdf") == "Tax return 2025.pdf")
        #expect(DownloadNaming.sanitized("Tax return 2025.pdf", original: "a3f9c2e1.PDF") == "Tax return 2025.PDF")
        #expect(DownloadNaming.sanitized("Tax return 2025.docx", original: "a3f9c2e1.pdf") == "Tax return 2025.pdf")
        #expect(DownloadNaming.sanitized("Report v2.1", original: "x.pdf") == "Report v2.1.pdf")
        #expect(DownloadNaming.sanitized("..hidden/evil:name..  ", original: "x.pdf") == "hidden evil name.pdf")
        #expect(DownloadNaming.sanitized("Line one\nSecond line", original: "x.txt") == "Line one.txt")
        #expect(DownloadNaming.sanitized("Tab\tseparated\u{0007}name", original: "x.txt") == "Tab separated name.txt")
        #expect(DownloadNaming.sanitized("Mom's recipes", original: "scan.pdf") == "Mom's recipes.pdf")
        #expect(DownloadNaming.sanitized("Backup", original: "a1b2c3d4.tar.gz") == "Backup.tar.gz")
        #expect(DownloadNaming.sanitized("Backup.tar.gz", original: "a1b2c3d4.tar.gz") == "Backup.tar.gz")
        #expect(DownloadNaming.sanitized("Notes", original: "123456") == "Notes")
        #expect(DownloadNaming.sanitized("   \"\" ...", original: "x.pdf") == nil)
        #expect(DownloadNaming.sanitized("", original: "x.pdf") == nil)
        #expect(DownloadNaming.sanitized("REPORT", original: "report.pdf") == nil)
        #expect(DownloadNaming.sanitized("report.pdf", original: "Report.PDF") == nil)

        let long = DownloadNaming.sanitized(Array(repeating: "lorem", count: 30).joined(separator: " "), original: "x.pdf")
        #expect(long != nil)
        #expect((long?.dropLast(4).count ?? 0) <= 80)
        #expect(long?.hasSuffix("lorem.pdf") == true)
        let unbroken = DownloadNaming.sanitized(String(repeating: "x", count: 100), original: "x.pdf")
        #expect(unbroken == String(repeating: "x", count: 80) + ".pdf")
    }

    @Test func rejectsPlaceholderNames() {
        #expect(DownloadNaming.sanitized("short description of the text", original: "3f9a7c21.txt") == nil)
        #expect(DownloadNaming.sanitized("New file name", original: "3f9a7c21.txt") == nil)
        #expect(DownloadNaming.sanitized("Download", original: "3f9a7c21.txt") == nil)
        #expect(DownloadNaming.sanitized("Spring recital program", original: "3f9a7c21.pdf") == "Spring recital program.pdf")
    }

    @Test func namesOnlyWithAPageTitle() {
        #expect(DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "Spring recital - School news"))
        #expect(DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "Invoices"))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: nil))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "  "))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "127.0.0.1"))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "example.com"))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "https://example.com/files"))
        #expect(!DownloadNaming.hasContext(filename: "3f9a7c21.pdf", pageTitle: "3f9a7c21.pdf"))
    }
}
