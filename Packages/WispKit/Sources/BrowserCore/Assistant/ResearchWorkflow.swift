import Foundation

/// A reusable question. Source IDs and page contents never belong to a saved command.
public struct ResearchWorkflow: Codable, Sendable, Identifiable, Equatable {
    public let name: String
    public let prompt: String
    public var id: String { name.lowercased() }

    public init?(name: String, prompt: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...32).contains(name.count), name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" }),
              (1...500).contains(prompt.count) else { return nil }
        self.name = name
        self.prompt = prompt
    }

    public static func matches(_ text: String, in workflows: [ResearchWorkflow]) -> [ResearchWorkflow] {
        let prefix = text.dropFirst(2).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return workflows.filter { $0.id.hasPrefix(prefix) }.sorted { $0.id < $1.id }
    }
}
