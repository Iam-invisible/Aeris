import BrowserCore
import Foundation
import Observation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// One conversation with the selected model about a page or about anything. Kept in memory only, one per
/// window, and gone when the window closes or the chat starts over. It remembers itself: every answer and
/// plan sees the chat so far, and when the model's small context fills up a fresh session starts from a recap.
/// With "Memory about you" on, it also uses and adds to `AssistantMemoryStore`.
@MainActor
@Observable
public final class AssistantChat {
    public struct Message: Identifiable, Equatable, Sendable {
        /// `remembered`: a fact kept in "Memory about you", shown with a way to forget it.
        public enum Role: Sendable { case user, assistant, note, plan, remembered }
        public let id = UUID()
        public let role: Role
        public var text: String
        /// For `.plan` messages: the browser actions planned for the request above, and how far they got.
        public var run: ActionRun?
        /// For `.remembered` messages: the fact, until it's forgotten.
        public var factID: UUID?
        /// Keep local memory commands, browser plans and their replies out of cloud follow-ups.
        var staysOnMac = false
    }

    /// The page the chat is about, or nil for a general chat.
    public private(set) var page: PageText?
    public private(set) var messages: [Message] = []
    public private(set) var isResponding = false
    /// What the assistant is doing before its answer starts ("Reading part 2 of 4…"); nil while it just thinks.
    public private(set) var status: String?

    /// "Memory about you" for this chat. Shell sets it; private windows keep it off.
    @ObservationIgnored public var memoryMode: @MainActor () -> AssistantMode = { .off }

    /// Who answers. Shell sets it from the settings; private windows stay with the model on the Mac.
    @ObservationIgnored public var engine: @MainActor () -> ChatEngine = { .appleIntelligence }
    /// Who this chat has been with so far. Another choice starts a new chat (`followEngine`).
    @ObservationIgnored private var engineInUse: ChatEngine?

    /// The last thing asked to be done in this chat, for "try again" and "do that again".
    public private(set) var lastActionRequest: String?

    @ObservationIgnored private var session: AnyObject?
    /// How many messages the current model session has seen; later ones (a plan that ran) are caught up on.
    @ObservationIgnored private var sessionSeen = 0
    /// Roughly how many characters the session holds, to start a fresh one before it overflows.
    @ObservationIgnored private var sessionLoad = 0
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(page: PageText?) {
        self.page = page
    }

    /// Starts over, about another page (or none).
    public func reset(page: PageText?) {
        stop()
        self.page = page
        messages = []
        session = nil
        lastActionRequest = nil
        sessionSeen = 0
        sessionLoad = 0
    }

    /// Switching providers keeps the page but never carries the conversation across.
    public func followEngine() {
        let engine = engine()
        if let engineInUse, engineInUse != engine, !messages.isEmpty { reset(page: page) }
        engineInUse = engine
    }

    public func stop() {
        task?.cancel()
        task = nil
        isResponding = false
        status = nil
    }

    /// Asks a question. The answer streams into a new message.
    public func send(_ text: String) {
        followEngine()
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isResponding, !handledAsMemoryCommand(question) else { return }
        messages.append(Message(role: .user, text: question))
        run { chat in
            try await chat.stream(question)
            await chat.learn(from: question)
        }
    }

    /// Summarizes the page in a few bullet points. Long pages are summarized in parts, then combined.
    public func summarize() {
        followEngine()
        guard let page, !isResponding else { return }
        messages.append(Message(role: .user, text: "Summarize this page"))
        run { chat in try await chat.summary(of: page) }
    }

    /// Asks the assistant to do something in the browser. The plan appears as a `.plan` message; `planned`
    /// gets its ID (to run it right away in automatic mode). When nothing could be planned and
    /// `answerOtherwise` is true, the request is answered like a question instead.
    public func act(_ request: String, context: @escaping @MainActor () async -> ActionContext,
                    answerOtherwise: Bool, planned: @escaping @MainActor (UUID) -> Void) {
        followEngine()
        let text = request.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isResponding, !handledAsMemoryCommand(text) else { return }
        // "Try again" plans the last request again, not the words "try again".
        let request = ActionDetection.isRetry(text) ? (lastActionRequest ?? text) : text
        lastActionRequest = request
        let conversation = ConversationRecap.text(recapTurns(messages[...]), maxCharacters: AssistantPrompts.actionRecapBudget)
        let requestIndex = messages.count
        messages.append(Message(role: .user, text: text, staysOnMac: true))
        run { chat in
            chat.status = "Planning"
            let result = try await ActionPlanner.plan(for: request, context: await context(), conversation: conversation)
            try Task.checkCancellation()
            chat.status = nil
            if !result.plan.isEmpty {
                var message = Message(role: .plan, text: result.reply)
                message.run = ActionRun(plan: result.plan)
                chat.messages.append(message)
                planned(message.id)
            } else if result.plan.problems.isEmpty, answerOtherwise {
                chat.messages[requestIndex].staysOnMac = false
                try await chat.stream(request)
            } else {
                let problems = result.plan.visibleNotes
                chat.messages.append(Message(role: .assistant, text: problems.isEmpty
                    ? (result.reply.isEmpty ? "The assistant couldn't turn that into something to do." : result.reply)
                    : problems.joined(separator: "\n"), staysOnMac: true))
            }
        }
    }

    /// Changes a plan message's run (Run, a step's result, Undo).
    public func updateRun(_ id: UUID, _ change: (inout ActionRun) -> Void) {
        guard let index = messages.firstIndex(where: { $0.id == id }), var run = messages[index].run else { return }
        change(&run)
        messages[index].run = run
    }

    public func run(for id: UUID) -> ActionRun? {
        messages.first { $0.id == id }?.run
    }

    private func run(_ work: @escaping @MainActor (AssistantChat) async throws -> Void) {
        isResponding = true
        task = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            do {
                try await work(self)
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.note(AssistantErrors.message(for: error))
                if AssistantErrors.isContextFull(error) { self.session = nil }
            }
            guard !Task.isCancelled else { return }
            self.isResponding = false
            self.status = nil
            self.task = nil
        }
    }

    private func note(_ text: String) {
        if let last = messages.last, last.role == .assistant, last.text.isEmpty { messages.removeLast() }
        messages.append(Message(role: .note, text: text))
    }

    /// Answers `prompt` in the chat's model session. The session is reused while it has room; it's caught up
    /// on anything it missed (a plan that ran), and replaced by a fresh one that starts from a recap of the chat
    /// when it's nearly full, or when the model says it overflowed.
    private func stream(_ prompt: String) async throws {
        try Task.checkCancellation()
        // Use the choice at submission, even if Settings changed before this task began.
        if let engineInUse, engineInUse != .appleIntelligence {
            return try await remoteAnswer(prompt, using: engineInUse)
        }
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        // Everything before the question being answered.
        let earlier = messages.last?.role == .user ? messages.count - 1 : messages.count
        var session = self.session as? LanguageModelSession
        var text = prompt
        if session != nil {
            let missed = ConversationRecap.text(recapTurns(messages[min(sessionSeen, earlier)..<earlier]), maxCharacters: 1_000)
            text = AssistantPrompts.catchingUp(prompt, since: missed)
            if sessionLoad + text.count > AssistantPrompts.sessionCharacterBudget { session = nil }
        }
        if session == nil {
            session = freshSession(recapOf: earlier, budget: recapBudget)
            text = prompt
        }
        messages.append(Message(role: .assistant, text: ""))
        let index = messages.count - 1
        do {
            try await streamAnswer(session!, text, into: index)
        } catch where AssistantErrors.isContextFull(error) {
            try Task.checkCancellation()
            // Too long after all: once more from a shorter recap, so the chat carries on instead of failing.
            session = freshSession(recapOf: earlier, budget: recapBudget / 3)
            text = prompt
            messages[index].text = ""
            try await streamAnswer(session!, text, into: index)
        }
        try Task.checkCancellation()
        sessionLoad += text.count + messages[index].text.count
        sessionSeen = messages.count
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    #if canImport(FoundationModels)
    @available(macOS 26, *)
    private func streamAnswer(_ session: LanguageModelSession, _ prompt: String, into index: Int) async throws {
        for try await snapshot in session.streamResponse(to: prompt) {
            try Task.checkCancellation()
            messages[index].text = snapshot.content
        }
    }

    /// A new model session for this chat: its instructions, what's remembered about the user (when memory is
    /// on), and the chat's first `count` messages as a recap.
    @available(macOS 26, *)
    private func freshSession(recapOf count: Int, budget: Int) -> LanguageModelSession {
        let recap = ConversationRecap.text(recapTurns(messages[..<count]), maxCharacters: budget)
        let instructions = AssistantPrompts.chatInstructions(page: page, aboutUser: aboutUser, recap: recap)
        let session = LanguageModelSession(model: .default, instructions: instructions)
        self.session = session
        sessionLoad = instructions.count
        return session
    }
    #endif

    /// Only the remote provider selected for this conversation receives the question.
    private func remoteAnswer(_ prompt: String, using provider: ChatEngine) async throws {
        let earlier = messages.last?.role == .user ? messages.count - 1 : messages.count
        let turns = recapTurns(messages[..<earlier].filter { !$0.staysOnMac }[...])
        let message = RemoteChatPrompt.message(prompt, page: page, earlier: turns)
        messages.append(Message(role: .assistant, text: ""))
        let index = messages.count - 1
        switch provider {
        case .chatGPT:
            let answer = try await CodexCLI.answer(to: message)
            try Task.checkCancellation()
            messages[index].text = answer
        case .claude:
            for try await text in ClaudeCode.answer(to: message) {
                try Task.checkCancellation()
                messages[index].text = text
            }
        case .appleIntelligence: throw AssistantErrors.Unavailable()
        }
        // A stopped stream ends without an error; nothing after this may touch the chat.
        try Task.checkCancellation()
    }

    private var recapBudget: Int { page == nil ? AssistantPrompts.generalRecapBudget : AssistantPrompts.pageRecapBudget }

    /// What the model reads about the user: nothing unless "Memory about you" is on here.
    private var aboutUser: String? {
        memoryMode() == .off ? nil : AssistantMemoryStore.shared.promptBlock
    }

    /// Messages as recap turns. Notes (errors) are left out; a plan says what it did to which tabs.
    private func recapTurns(_ slice: ArraySlice<Message>) -> [ConversationRecap.Turn] {
        slice.compactMap { message in
            switch message.role {
            case .user: .init(.user, message.text)
            case .assistant: .init(.assistant, message.text)
            case .plan: message.run.map { .init(.action, ConversationRecap.line(for: $0)) }
            case .remembered: message.factID == nil ? nil : .init(.memory, message.text)
            case .note: nil
            }
        }
    }

    // MARK: Memory about you

    /// "Remember that …", "forget …", "what do you know about me": answered here without the model.
    private func handledAsMemoryCommand(_ text: String) -> Bool {
        guard let command = MemoryCommand.parse(text) else { return false }
        messages.append(Message(role: .user, text: text, staysOnMac: true))
        let on = memoryMode() != .off
        switch command {
        case .remember(let fact):
            guard on else {
                reply("Memory about you is off. Turn it on in Settings ▸ Tools to save a fact.")
                break
            }
            if let kept = AssistantMemoryStore.shared.add(fact, source: .told) {
                var message = Message(role: .remembered, text: kept.text)
                message.factID = kept.id
                messages.append(message)
            } else if MemoryText.isPrivate(fact) {
                reply("I don't save health, money, beliefs or contact details between chats.")
            } else {
                reply("Try saying it in one short sentence, like “remember that I'm learning Spanish”.")
            }
        case .forget(let words):
            let gone = AssistantMemoryStore.shared.forget(matching: words)
            reply(gone.isEmpty ? "I don't remember anything like that."
                : "Forgotten:\n" + gone.map { "• \($0.text)" }.joined(separator: "\n"))
        case .forgetAll:
            let had = !AssistantMemoryStore.shared.facts.isEmpty
            AssistantMemoryStore.shared.removeAll()
            reply(had ? "Done. I've forgotten everything I remembered about you." : "There was nothing to forget.")
        case .list:
            let facts = AssistantMemoryStore.shared.facts
            if !facts.isEmpty {
                reply("Here's what I remember about you:\n" + facts.map { "• \($0.text)" }.joined(separator: "\n")
                      + "\n\nYou can delete any of these in Settings ▸ Tools.")
            } else if on {
                reply(memoryMode() == .automatic
                      ? "Nothing yet. Tell me about what you're working on, or say “remember that …”."
                      : "Nothing yet. Say “remember that …” and I'll keep it for later chats.")
            } else {
                reply("Nothing. Memory about you is off, so only this chat is remembered. You can turn it on in Settings ▸ Tools.")
            }
        }
        return true
    }

    private func reply(_ text: String) {
        messages.append(Message(role: .assistant, text: text, staysOnMac: true))
    }

    /// With memory set to Automatically, keeps lasting facts the user just said about themselves.
    private func learn(from message: String) async {
        // Cloud chats neither read nor add to local memory automatically.
        guard engineInUse == .appleIntelligence, memoryMode() == .automatic, MemoryLearning.mightMentionSelf(message) else { return }
        let facts = await MemoryLearner.facts(in: message)
        guard !Task.isCancelled else { return }
        for fact in facts {
            guard let kept = AssistantMemoryStore.shared.add(fact, source: .learned) else { continue }
            var note = Message(role: .remembered, text: kept.text)
            note.factID = kept.id
            messages.append(note)
        }
    }

    /// Forget from the chat: the "Forget" button next to something just remembered.
    public func forgetRemembered(_ messageID: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }), let id = messages[index].factID else { return }
        AssistantMemoryStore.shared.remove(id)
        messages[index].factID = nil
    }

    private func summary(of page: PageText) async throws {
        if engineInUse != .appleIntelligence { return try await stream(AssistantPrompts.summaryPrompt) }
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let parts = TextChunker.chunks(page.text, maxCharacters: AssistantPrompts.pageTextBudget, maxChunks: 4)
        if parts.count <= 1 {
            try await stream(AssistantPrompts.summaryPrompt)
            return
        }
        // Each part in a fresh session, so no single prompt is too long for the model.
        messages.append(Message(role: .assistant, text: ""))
        let index = messages.count - 1
        var summaries: [String] = []
        for (offset, part) in parts.enumerated() {
            try Task.checkCancellation()
            status = "Reading part \(offset + 1) of \(parts.count)…"
            let reader = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
            let response = try await reader.respond(to: AssistantPrompts.chunkSummaryPrompt(part, part: offset + 1, of: parts.count))
            summaries.append(response.content)
        }
        status = nil
        let combiner = LanguageModelSession(model: .default, instructions: AssistantPrompts.generalInstructions)
        for try await snapshot in combiner.streamResponse(to: AssistantPrompts.combineSummariesPrompt(summaries)) {
            try Task.checkCancellation()
            messages[index].text = snapshot.content
        }
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }
}

/// Friendly words for the model's errors.
enum AssistantErrors {
    struct Unavailable: Error {}

    static func message(for error: Error) -> String {
        if let failure = error as? CodexFailure { return failure.message }
        if let failure = error as? ClaudeFailure { return failure.message }
        #if canImport(FoundationModels)
        if #available(macOS 26, *), let error = error as? LanguageModelSession.GenerationError {
            switch error {
            case .exceededContextWindowSize: return "This chat got too long for the model. Ask again to start fresh."
            case .guardrailViolation, .refusal: return "The assistant can't help with that."
            case .unsupportedLanguageOrLocale: return "The assistant doesn't support this language yet."
            case .assetsUnavailable: return "Apple Intelligence is still getting ready. Try again in a few minutes."
            case .rateLimited, .concurrentRequests: return "The assistant is busy. Try again in a moment."
            default: return "Something went wrong. Try again."
            }
        }
        #endif
        if error is Unavailable { return AssistantStatus.needsNewerMacOS.message ?? "The assistant isn't available." }
        if isContextFull(error) { return "That was too long for the on-device model. Try asking for less at once." }
        return "Something went wrong. Try again."
    }

    static func isContextFull(_ error: Error) -> Bool {
        #if canImport(FoundationModels)
        if #available(macOS 26, *), let error = error as? LanguageModelSession.GenerationError,
           case .exceededContextWindowSize = error { return true }
        #endif
        // Tool calling can also run out of room with an error that isn't a GenerationError ("Retained context
        // leaves no room to generate within the model's 4096-token context window").
        let text = String(describing: error).lowercased()
        return text.contains("context window") || text.contains("maximum allowed context")
    }
}
