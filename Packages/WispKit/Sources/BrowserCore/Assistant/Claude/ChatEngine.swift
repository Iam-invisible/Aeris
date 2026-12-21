import Foundation

/// Who answers in the assistant's chat. Only the chat and its page summaries have a choice: everything the assistant
/// does by itself or to your tabs (names, tidying, plans, quizzes, memory) stays with the model on the Mac.
public enum ChatEngine: String, Codable, CaseIterable, Sendable, Identifiable {
    case appleIntelligence, claude, chatGPT

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleIntelligence: "Apple Intelligence"
        case .claude: "Claude"
        case .chatGPT: "ChatGPT"
        }
    }

    /// The small print under the chat: where the words go, and that they can be wrong.
    public var footnote: String {
        switch self {
        case .appleIntelligence: "Answers are made on your Mac and can be wrong."
        case .chatGPT: "OpenAI receives your chat and its page. Codex usage limits apply. Answers can be wrong."
        case .claude: "Your chat and the page it's about go to Anthropic and count toward your Claude plan. Answers can be wrong."
        }
    }
}
