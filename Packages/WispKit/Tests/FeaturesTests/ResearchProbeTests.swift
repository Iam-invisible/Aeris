import Assistant
import BrowserCore
import Foundation
import Testing

@Suite("Research with Apple Intelligence", .enabled(if: ProcessInfo.processInfo.environment["WISP_MODEL_PROBE"] == "1"))
struct ResearchProbeTests {
    @Test @MainActor func sixProducts() async throws {
        let pages = [1299, 1099, 1400, 1700, 1350, 1450].enumerated().map { index, price in
            PageText(title: "Laptop \(index+1)", url: nil,
                     text: "This laptop costs $\(price) and lasts \([9,8,16,20,11,10][index]) hours on battery.")
        }
        let brief = try await ResearchAssistant.read(pages, question: "Which laptop has the longest battery life under $1500?")
        print(brief.markdown, "Choice", brief.recommendation ?? 0)
        #expect(!brief.findings.isEmpty)
        #expect(brief.recommendation == 3)
    }
}
