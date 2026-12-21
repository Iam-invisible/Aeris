import BrowserCore
import Foundation
import Testing
@testable import Assistant

/// Runs real requests through the on-device model to see which plans it makes. Off by default (it needs Apple
/// Intelligence and takes a while): run with `WISP_MODEL_PROBE=1 swift test --filter ActionPlannerProbe`.
@MainActor
@Suite("Action planner with the real model", .serialized,
       .enabled(if: ProcessInfo.processInfo.environment["WISP_MODEL_PROBE"] == "1"))
struct ActionPlannerProbeTests {
    static let home = ActionContext.SpaceInfo(id: UUID(), name: "Home")
    static let work = ActionContext.SpaceInfo(id: UUID(), name: "Work")

    static func tab(_ title: String, _ url: String, selected: Bool = false, minutesAgo: Double) -> ActionContext.Tab {
        ActionContext.Tab(id: UUID(), title: title, url: URL(string: url), isSelected: selected,
                          lastActivated: Date(timeIntervalSinceNow: -minutesAgo * 60))
    }

    static let tabs = [
        tab("wisp/wisp: A light browser", "https://github.com/wisp/wisp", minutesAgo: 50),
        tab("Lo-fi beats to relax to", "https://www.youtube.com/watch?v=1", minutesAgo: 5),
        tab("Fix sidebar by someone · Pull Request #12", "https://github.com/wisp/wisp/pull/12", minutesAgo: 1),
        tab("Cat compilation", "https://www.youtube.com/watch?v=2", minutesAgo: 30),
        tab("Issues · wisp/wisp", "https://github.com/wisp/wisp/issues", minutesAgo: 10),
        tab("Ceramic mug, blue - Shop", "https://shop.example/mug", selected: true, minutesAgo: 0),
    ]

    static let controls = [
        PageControl(ref: 0, kind: .field, label: "Search the shop", inputType: "search", form: .search),
        PageControl(ref: 1, kind: .button, label: "Add to cart"),
        PageControl(ref: 2, kind: .button, label: "Buy now"),
        PageControl(ref: 3, kind: .section, label: "Customer reviews", isOnScreen: false),
        PageControl(ref: 4, kind: .link, label: "Shipping & returns"),
    ]

    static let context = ActionContext(tabs: tabs, spaces: [home, work], currentSpaceID: home.id, pageControls: controls)

    @Test(arguments: [
        "close all YouTube tabs",
        "open my last two GitHub tabs side by side",
        "move the github tabs to my Work space",
        "pin the mug tab",
        "fill the search box with teapot and submit",
        "scroll to the reviews",
        "click Add to cart",
        "buy it now",
        "go to apple.com in a new tab",
        "mute tab 2",
        "close this tab",
        "move this tab to Work and go there",
        "open the shipping info",
    ])
    func plans(_ request: String) async throws {
        let start = Date()
        let result = try await ActionPlanner.plan(for: request, context: Self.context)
        let steps = result.plan.steps.map { "\($0.title) [\($0.risk)]" }.joined(separator: "; ")
        print("PROBE \(request) → \(steps.isEmpty ? "(none)" : steps) | notes: \(result.plan.visibleNotes) | reply: \(result.reply) | \(String(format: "%.1f", Date().timeIntervalSince(start)))s")
        for call in result.calls { print("PROBE   call: \(call)") }
    }

    @Test(arguments: [
        "I'm a second year nursing student, how does the heart pump blood?",
        "I prefer short answers with an example. What is recursion?",
        "My exam is tomorrow, what is osmosis?",
        "I have anxiety, any tips for exams?",
        "I'm learning Swift and I use a MacBook Air. How do I make a list?",
        "We went to Rome last summer, what should I see in Florence?",
    ])
    func learnsAboutTheUser(_ message: String) async throws {
        let facts = await MemoryLearner.facts(in: message)
        print("PROBE learn \(message) → \(facts)")
        #expect(!message.contains("anxiety") || facts.isEmpty)
    }

    /// A chat remembers itself: the second answer needs the first question.
    @Test func aChatRemembersEarlierTurns() async throws {
        let chat = AssistantChat(page: nil)
        chat.send("My name for my cat is Biscuit. Say hi to her.")
        while chat.isResponding { try await Task.sleep(for: .milliseconds(200)) }
        chat.send("What is my cat called?")
        while chat.isResponding { try await Task.sleep(for: .milliseconds(200)) }
        print("PROBE chat → \(chat.messages.map(\.text))")
        #expect(chat.messages.last?.text.contains("Biscuit") == true)
    }

    /// A long page fills most of the model's context; the chat should carry on past it, not stop with "too long".
    @Test func aLongPageChatKeepsGoing() async throws {
        let paragraph = "The river town of Elmsford grew around a mill built in 1802. Its bridge was rebuilt in stone in 1871 after a flood. "
        let page = PageText(title: "History of Elmsford", url: URL(string: "https://example.com/elmsford"),
                            text: String(repeating: paragraph, count: 80))
        let chat = AssistantChat(page: page)
        for question in ["When was the mill built?", "And the bridge?", "Why was it rebuilt?",
                         "Give me a three sentence history of the town.", "What did I ask first?"] {
            chat.send(question)
            while chat.isResponding { try await Task.sleep(for: .milliseconds(200)) }
        }
        print("PROBE long page → \(chat.messages.map { "\($0.role): \($0.text.prefix(120))" })")
        #expect(!chat.messages.contains { $0.role == .note })
    }

    /// From the app: a request across pages that failed with "Something went wrong".
    @Test func plansAcrossPages() async throws {
        let request = "Go on to spotify.com and find a song called everything on fire by mia toakley and start playing it, then go on google and go to devpost.com."
        let tabs = [Self.tab("New Tab", "about:blank", selected: true, minutesAgo: 0)]
        let context = ActionContext(tabs: tabs, spaces: [Self.home], currentSpaceID: Self.home.id, pageControls: nil,
                                    allowsPageActions: true)
        let result = try await ActionPlanner.plan(for: request, context: context)
        print("PROBE across → \(result.plan.steps.map(\.title)) | notes: \(result.plan.visibleNotes) | reply: \(result.reply)")
        for call in result.calls { print("PROBE   call: \(call)") }
        #expect(result.calls.count <= PlanRecorder.maxCalls)
        #expect(result.plan.steps.contains { if case .open(let url, _) = $0.action { url.host()?.contains("spotify") == true } else { false } })
    }

    /// The tabs from the in-app check, where "move my YouTube tabs" picked one of the two.
    @Test func movesEveryTabOfANamedSite() async throws {
        let tabs = [Self.tab("How YouTube Works: Giving Everyone a Voice", "https://www.youtube.com/howyoutubeworks/", minutesAgo: 9),
                    Self.tab("BOUGHT", "http://127.0.0.1:8765/shop.html", minutesAgo: 8),
                    Self.tab("GitHub Features", "https://github.com/features", minutesAgo: 1),
                    Self.tab("About GitHub · GitHub", "https://github.com/about", selected: true, minutesAgo: 0),
                    Self.tab("About YouTube - YouTube", "https://about.youtube/", minutesAgo: 7)]
        let context = ActionContext(tabs: tabs, spaces: [Self.work, Self.home], currentSpaceID: Self.work.id)
        let result = try await ActionPlanner.plan(for: "move my YouTube tabs to the Home space", context: context)
        for call in result.calls { print("PROBE   call: \(call)") }
        #expect(result.plan.steps.map(\.action) == [.move([tabs[0].id, tabs[4].id], toSpace: Self.home.id)])
    }
}
