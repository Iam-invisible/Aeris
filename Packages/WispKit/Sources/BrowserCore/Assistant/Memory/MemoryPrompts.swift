import Foundation

/// The wording for the assistant's memory: the chat so far (when a model session has to start again) and what
/// it remembers about the user, plus the prompt that picks facts out of a message.
extension AssistantPrompts {
    /// Characters of recap for a chat about a page, whose text already fills most of the context.
    public static let pageRecapBudget = 1_500
    /// Characters of recap for a chat that isn't about a page.
    public static let generalRecapBudget = 4_000
    /// Roughly how many characters a model session can hold (the instructions, every prompt and answer) before
    /// the chat starts a fresh session from a recap. The on-device model holds 4,096 tokens; this leaves room
    /// for the next answer.
    public static let sessionCharacterBudget = 11_000

    /// Instructions for a chat: the general or page instructions, then what's remembered about the user, then
    /// the conversation so far when the session is starting over.
    public static func chatInstructions(page: PageText?, aboutUser: String?, recap: String?) -> String {
        var parts = [page.map(pageInstructions(for:)) ?? generalInstructions]
        if let aboutUser, !aboutUser.isEmpty {
            parts.append("""
                What you know about the user from earlier chats. Use it when it helps the answer, and don't \
                mention it otherwise:
                \(aboutUser)
                """)
        }
        if let recap, !recap.isEmpty {
            parts.append("The conversation so far, oldest first:\n\(recap)")
        }
        return parts.joined(separator: "\n\n")
    }

    /// A question with what happened in the chat since the model last answered (a plan that ran, a note), so
    /// "what did you just close?" has an answer.
    public static func catchingUp(_ question: String, since recap: String) -> String {
        guard !recap.isEmpty else { return question }
        return "Since your last answer, in this chat:\n\(recap)\n\nThe user now says: \(question)"
    }

    public static let learnInstructions = """
        You pick out lasting facts a person states about themselves in their message: what they study or work \
        on, their level, their goals, the tools and languages they use, and how they like answers. Use only \
        their own words; never guess or add anything they didn't write. Write each fact as one short sentence \
        that starts with "You" or "Your". Leave out the question itself, anything true only for now, and \
        anything about health, money, beliefs, relationships or how to contact or find them. Most messages \
        state no such facts: then give an empty list.
        """

    public static func learnPrompt(_ message: String) -> String {
        "The person wrote:\n\(truncated(singleLine(message), to: 1_200))"
    }
}
