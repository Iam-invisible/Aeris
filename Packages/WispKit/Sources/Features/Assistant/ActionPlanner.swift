import BrowserCore
import Foundation
import Synchronization
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Plans browser actions for a request with the on-device model's tool calling. The tools don't do anything:
/// each one adds a checked step to an `ActionPlan` (see `ActionPlanBuilder`), which the window shows and runs
/// once it's approved. Only the tools whose mode is on are offered, which also keeps the prompt small.
public enum ActionPlanner {
    /// The plan, and the model's own sentence about it (shown when nothing could be planned).
    public struct Result: Sendable {
        public var plan: ActionPlan
        public var reply: String
        /// Each tool call and its arguments, for tuning the prompt in tests.
        var calls: [String] = []
    }

    @MainActor
    /// `conversation` is the chat so far (`ConversationRecap`), so "close them" can mean the tabs just talked about.
    public static func plan(for request: String, context: ActionContext, conversation: String = "") async throws -> Result {
        #if canImport(FoundationModels)
        guard #available(macOS 26, *) else { throw AssistantErrors.Unavailable() }
        let recorder = PlanRecorder(context: context, request: request)
        var tools: [any Tool] = []
        if context.allowsTabActions {
            tools += [TabsTool(recorder: recorder), MoveTabsTool(recorder: recorder), OpenTool(recorder: recorder)]
            if context.spaces.count > 1 { tools.append(SpaceTool(recorder: recorder)) }
        }
        if context.selectedTab?.url != nil { tools.append(NavigateTool(recorder: recorder)) }
        if context.allowsPageActions {
            tools += [ClickTool(recorder: recorder), TypeTool(recorder: recorder), ScrollTool(recorder: recorder)]
        }
        let session = LanguageModelSession(model: .default, tools: tools,
                                           instructions: AssistantPrompts.actionInstructions(for: context, conversation: conversation))
        do {
            let response = try await session.respond(to: request)
            return Result(plan: recorder.plan, reply: response.content, calls: recorder.calls)
        } catch {
            // The small model sometimes loops (the same call again and again) until its context is full, or the
            // recorder stops it. What it planned before that is still a good plan; with nothing planned, say why.
            try Task.checkCancellation()
            guard recorder.wasStopped || AssistantErrors.isContextFull(error) || !recorder.plan.steps.isEmpty else { throw error }
            var plan = recorder.plan
            if plan.steps.isEmpty, plan.problems.isEmpty {
                plan.problems.append("That was a lot to plan at once. Try one or two things at a time, like “open spotify.com”.")
            }
            return Result(plan: plan, reply: "", calls: recorder.calls)
        }
        #else
        throw AssistantErrors.Unavailable()
        #endif
    }

    /// The friendly message for an error from `plan(for:context:)`.
    public static func message(for error: Error) -> String { AssistantErrors.message(for: error) }
}

/// The plan being built while the model calls tools. Tools are `Sendable` and called off the main actor, so
/// the builder sits behind a mutex.
final class PlanRecorder: Sendable {
    /// Calls before planning stops: a request rarely needs more, and a looping model would fill its context.
    static let maxCalls = 14
    /// Calls that added nothing ("Already planned", "Skipped") before planning stops.
    static let maxWastedCalls = 3

    private let builder: Mutex<ActionPlanBuilder>
    private let log = Mutex<[String]>([])
    private let wasted = Mutex(0)
    private let stopped = Mutex(false)

    /// Thrown from a tool to end the model's turn when it's looping.
    struct Stop: Error {}

    init(context: ActionContext, request: String) {
        builder = Mutex(ActionPlanBuilder(context: context, request: request))
    }

    var plan: ActionPlan { builder.withLock { $0.plan } }
    var calls: [String] { log.withLock { $0 } }

    var wasStopped: Bool { stopped.withLock { $0 } }

    func record(_ call: String, _ body: (inout ActionPlanBuilder) -> String) throws -> String {
        let count = log.withLock { $0.count }
        guard count < Self.maxCalls, wasted.withLock({ $0 }) < Self.maxWastedCalls else {
            stopped.withLock { $0 = true }
            throw Stop()
        }
        let reply = builder.withLock { body(&$0) }
        log.withLock { $0.append("\(call) → \(reply)") }
        if !reply.hasPrefix("Planned") { wasted.withLock { $0 += 1 } }
        return reply
    }
}

#if canImport(FoundationModels)
@available(macOS 26, *)
@Generable
enum TabCommandChoice: String {
    case show, close, pin, unpin, mute, unmute, sideBySide

    var command: TabCommand { TabCommand(rawValue: rawValue) ?? .show }
}

@available(macOS 26, *)
@Generable
struct TabsArguments {
    @Guide(description: "show switches to the tab; sideBySide shows two tabs in split view")
    var command: TabCommandChoice
    @Guide(description: "Numbers of the tabs from the list, or empty")
    var tabNumbers: [Int]
    @Guide(description: "A site or words in the titles, like youtube; or current, or all. Empty when using numbers")
    var matching: String
    @Guide(description: "Only the most recently used this many tabs, or 0 for all that match")
    var count: Int
}

@available(macOS 26, *)
struct TabsTool: Tool {
    let recorder: PlanRecorder
    let name = "tabs"
    let description = "Switch to, close, pin, unpin, mute, unmute or show side by side some of the open tabs."

    func call(arguments: TabsArguments) async throws -> String {
        let selector = TabSelector(numbers: arguments.tabNumbers, matching: arguments.matching, count: max(0, arguments.count))
        return try recorder.record("\(name) \(arguments)") { $0.tabs(arguments.command.command, selector) }
    }
}

@available(macOS 26, *)
@Generable
struct MoveTabsArguments {
    @Guide(description: "Numbers of the tabs from the list, or empty")
    var tabNumbers: [Int]
    @Guide(description: "A site or words in the titles, or current, or all. Empty when using numbers")
    var matching: String
    @Guide(description: "Only the most recently used this many tabs, or 0 for all that match")
    var count: Int
    @Guide(description: "The name of the Space to move them to")
    var space: String
}

@available(macOS 26, *)
struct MoveTabsTool: Tool {
    let recorder: PlanRecorder
    let name = "moveTabs"
    let description = "Move tabs to another Space."

    func call(arguments: MoveTabsArguments) async throws -> String {
        let selector = TabSelector(numbers: arguments.tabNumbers, matching: arguments.matching, count: max(0, arguments.count))
        return try recorder.record("\(name) \(arguments)") { $0.move(selector, toSpace: arguments.space) }
    }
}

@available(macOS 26, *)
@Generable
struct SpaceArguments {
    @Guide(description: "The name of the Space")
    var space: String
}

@available(macOS 26, *)
struct SpaceTool: Tool {
    let recorder: PlanRecorder
    let name = "switchSpace"
    let description = "Go to another Space."

    func call(arguments: SpaceArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.switchSpace(arguments.space) }
    }
}

@available(macOS 26, *)
@Generable
struct OpenArguments {
    @Guide(description: "A web address the user gave, or words to search for")
    var addressOrSearch: String
    @Guide(description: "True to open a new tab, false to use the current tab")
    var newTab: Bool
}

@available(macOS 26, *)
struct OpenTool: Tool {
    let recorder: PlanRecorder
    let name = "open"
    let description = "Open a web address or search the web. Plan a site's clicks and typing right after opening it, before opening the next site."

    func call(arguments: OpenArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.open(arguments.addressOrSearch, newTab: arguments.newTab) }
    }
}

@available(macOS 26, *)
@Generable
enum NavigationChoice: String {
    case back, forward, reload, reader

    var command: NavigationCommand { NavigationCommand(rawValue: rawValue) ?? .reload }
}

@available(macOS 26, *)
@Generable
struct NavigateArguments {
    @Guide(description: "reader opens the page in a clean reading view")
    var action: NavigationChoice
}

@available(macOS 26, *)
struct NavigateTool: Tool {
    let recorder: PlanRecorder
    let name = "navigate"
    let description = "Go back, go forward, reload the current page or open it in Reader."

    func call(arguments: NavigateArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.navigate(arguments.action.command) }
    }
}

@available(macOS 26, *)
@Generable
struct ClickArguments {
    @Guide(description: "The button or link's text as it appears on the page, like Add to cart")
    var target: String
}

@available(macOS 26, *)
struct ClickTool: Tool {
    let recorder: PlanRecorder
    let name = "click"
    let description = "Click a button or link on the page, or on a page opened in an earlier step."

    func call(arguments: ClickArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.click(arguments.target) }
    }
}

@available(macOS 26, *)
@Generable
struct TypeArguments {
    @Guide(description: "The field's label or placeholder, like search or email")
    var field: String
    @Guide(description: "The exact text to type")
    var text: String
    @Guide(description: "True to submit or search after typing")
    var submit: Bool
}

@available(macOS 26, *)
struct TypeTool: Tool {
    let recorder: PlanRecorder
    let name = "typeText"
    let description = "Type text into a field on the page, or on a page opened in an earlier step, and optionally submit it."

    func call(arguments: TypeArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.fill(arguments.field, text: arguments.text, submit: arguments.submit) }
    }
}

@available(macOS 26, *)
@Generable
struct ScrollArguments {
    @Guide(description: "The heading or part of the page, like reviews")
    var target: String
}

@available(macOS 26, *)
struct ScrollTool: Tool {
    let recorder: PlanRecorder
    let name = "scrollTo"
    let description = "Scroll the page to a heading or part of it."

    func call(arguments: ScrollArguments) async throws -> String {
        try recorder.record("\(name) \(arguments)") { $0.scroll(to: arguments.target) }
    }
}
#endif
