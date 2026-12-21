import Foundation

/// One step of a plan, in words for the plan card.
public struct ActionStep: Identifiable, Equatable, Sendable {
    public let id: UUID
    public var action: BrowserAction
    /// "Close 3 tabs", "Click “Add to cart”".
    public var title: String
    /// The tabs' titles, for the chips under the step.
    public var tabTitles: [String]

    public init(id: UUID = UUID(), action: BrowserAction, title: String, tabTitles: [String] = []) {
        self.id = id
        self.action = action
        self.title = title
        self.tabTitles = tabTitles
    }

    public var risk: ActionRisk { action.risk }
}

/// What the assistant will do for a request: steps in order, plus notes for the user. Built by
/// `ActionPlanBuilder`, shown on the plan card, run by the window.
public struct ActionPlan: Equatable, Sendable {
    public var steps: [ActionStep]
    /// Worth saying whatever happens ("Split view shows two tabs at a time").
    public var notes: [String]
    /// Requests that couldn't be planned ("There's no Space named Work"). The model often retries with
    /// other words, so these are only shown when nothing could be planned.
    public var problems: [String]
    /// The tab whose page the page steps act on.
    public var pageTabID: UUID?

    public init(steps: [ActionStep] = [], notes: [String] = [], problems: [String] = [], pageTabID: UUID? = nil) {
        self.steps = steps
        self.notes = notes
        self.problems = problems
        self.pageTabID = pageTabID
    }

    /// What the card says under the steps.
    public var visibleNotes: [String] { steps.isEmpty ? notes + problems : notes }

    public var isEmpty: Bool { steps.isEmpty }
    public var highestRisk: ActionRisk { steps.map(\.risk).max() ?? .safe }
    public var needsConfirmation: Bool { highestRisk == .confirm }

    /// Steps that may run without asking in automatic mode: everything up to the first step that needs a
    /// confirm (later steps may depend on it, so they wait too).
    public var automaticPrefix: [ActionStep] {
        Array(steps.prefix { $0.risk != .confirm })
    }
}

/// Tab commands the model can ask for in one tool.
public enum TabCommand: String, CaseIterable, Sendable {
    case show, close, pin, unpin, mute, unmute, sideBySide
}

/// Page navigation the model can ask for in one tool.
public enum NavigationCommand: String, CaseIterable, Sendable {
    case back, forward, reload, reader
}

/// Turns the model's tool calls into a checked plan. Each call returns a short reply for the model ("Planned:
/// close 3 tabs." or why it couldn't), so it can try again or tell the user. Bad tab numbers, unknown
/// Spaces, made-up page controls and repeated steps never reach the plan.
public struct ActionPlanBuilder: Sendable {
    public static let maxSteps = 10

    public let context: ActionContext
    /// What the user asked, to keep steps they didn't ask for out (`ActionGrounding`). Empty skips the check.
    public let request: String
    public private(set) var plan = ActionPlan()
    /// What the page opened last was searched for ("everything on fire"), so a later "click Play" looks for the
    /// result's Play, not the player bar's.
    private var searchedFor: String?

    public init(context: ActionContext, request: String = "") {
        self.context = context
        self.request = request
    }

    /// The tabs a selector means. The model tends to give both numbers and words, and its numbers are often
    /// off by a few; unless the user said numbers, the words win when they match something.
    private func resolve(_ selector: TabSelector) -> [ActionContext.Tab] {
        var selector = selector
        if !request.isEmpty, !ActionGrounding.mentionsCount(request) { selector.count = 0 }
        // "these tabs" with tabs picked in the sidebar: the picked ones, whatever numbers the model guessed.
        if context.tabs.contains(where: \.isPicked), ActionGrounding.mentionsPickedTabs(request) {
            return TabSelector(matching: "these", count: selector.count).resolve(in: context.tabs)
        }
        if ActionGrounding.mentionsNumbers(request) { return selector.resolve(in: context.tabs) }
        var tabs = selector.resolve(in: context.tabs)
        if !selector.matching.isEmpty {
            let byWords = TabSelector(matching: selector.matching, count: selector.count).resolve(in: context.tabs)
            if !byWords.isEmpty { tabs = byWords }
        }
        return keepToNamedSites(tabs, count: selector.count)
    }

    /// When the request names a site ("move my YouTube tabs"), only that site's tabs: the model sometimes
    /// passes a number or title for a tab of another site, or "all", or the title of just one of them. When the
    /// request names one site and means all its tabs, or the model picked none of them, that site's tabs it is.
    private func keepToNamedSites(_ tabs: [ActionContext.Tab], count: Int) -> [ActionContext.Tab] {
        guard !ActionGrounding.mentionsCurrentTab(request) else { return tabs }
        let named = ActionGrounding.namedSiteTabs(request, in: context.tabs)
        guard !named.tabs.isEmpty else { return tabs }
        let ids = Set(named.tabs.map(\.id))
        let kept = tabs.filter { ids.contains($0.id) }
        if named.sites > 1 || (!kept.isEmpty && !named.everyTab) { return kept }
        guard count > 0, named.tabs.count > count else { return named.tabs }
        return Array(named.tabs.sorted { $0.lastActivated > $1.lastActivated }.prefix(count))
    }

    /// Tabs an earlier step already does the same thing to, so a second call that overlaps the first (all
    /// YouTube tabs, then one of them again) doesn't plan it twice.
    private func alreadyPlanned(_ command: TabCommand) -> Set<UUID> {
        Set(plan.steps.flatMap { step -> [UUID] in
            switch (step.action, command) {
            case (.close(let ids), .close): ids
            case (.pin(let ids, let pinned), .pin), (.pin(let ids, let pinned), .unpin): pinned == (command == .pin) ? ids : []
            case (.mute(let ids, let muted), .mute), (.mute(let ids, let muted), .unmute): muted == (command == .mute) ? ids : []
            default: []
            }
        })
    }

    /// A reply for the model when the request didn't ask for this kind of step.
    private func notAsked(_ kind: ActionGrounding.Kind) -> String? {
        ActionGrounding.allows(kind, request: request) ? nil
            : "Skipped: the user didn't ask for that. Only do what they asked."
    }

    private static func groundingKind(_ command: TabCommand) -> ActionGrounding.Kind {
        switch command {
        case .show: .show
        case .close: .close
        case .pin, .unpin: .pin
        case .mute, .unmute: .mute
        case .sideBySide: .sideBySide
        }
    }

    // MARK: Tabs and Spaces

    public mutating func tabs(_ command: TabCommand, _ selector: TabSelector) -> String {
        guard context.allowsTabActions else { return refuse("Tab actions are turned off in Settings.") }
        if let skipped = notAsked(Self.groundingKind(command)) { return skipped }
        var tabs = resolve(selector)
        guard !tabs.isEmpty else { return noTabs(selector) }
        if command != .show, command != .sideBySide {
            let planned = alreadyPlanned(command)
            tabs = tabs.filter { !planned.contains($0.id) }
            guard !tabs.isEmpty else { return "Already planned. Don't repeat it." }
        }
        switch command {
        case .show:
            let tab = tabs[0]
            // "Go on spotify.com" grounds a switch too; the model then picks the empty tab in front. Nothing to show.
            if tab.url == nil || tab.url?.scheme == "about" || (tab.isSelected && plan.steps.isEmpty) {
                return "Skipped: that tab is already in front or empty. Only do what they asked."
            }
            return add(.select(tab.id), "Switch to \(quoted(tab.title))", tabs: [tab])
        case .close:
            return add(.close(tabs.map(\.id)), tabs.count == 1 ? "Close \(quoted(tabs[0].title))" : "Close \(tabs.count) tabs",
                       tabs: tabs)
        case .pin, .unpin:
            let pinned = command == .pin
            tabs = tabs.filter { $0.isPinned != pinned }
            guard !tabs.isEmpty else { return "Those tabs are already \(pinned ? "pinned" : "unpinned")." }
            let verb = pinned ? "Pin" : "Unpin"
            return add(.pin(tabs.map(\.id), pinned: pinned),
                       tabs.count == 1 ? "\(verb) \(quoted(tabs[0].title))" : "\(verb) \(tabs.count) tabs", tabs: tabs)
        case .mute, .unmute:
            let muted = command == .mute
            tabs = tabs.filter { $0.isMuted != muted }
            guard !tabs.isEmpty else { return "Those tabs are already \(muted ? "muted" : "unmuted")." }
            let verb = muted ? "Mute" : "Unmute"
            return add(.mute(tabs.map(\.id), muted: muted),
                       tabs.count == 1 ? "\(verb) \(quoted(tabs[0].title))" : "\(verb) \(tabs.count) tabs", tabs: tabs)
        case .sideBySide:
            // One tab named: show it beside the current one.
            if tabs.count == 1, let current = context.selectedTab, current.id != tabs[0].id { tabs.insert(current, at: 0) }
            guard tabs.count >= 2 else { return refuse("Split view needs two different tabs.") }
            if tabs.count > 2 { note("Split view shows two tabs at a time, so it shows the first two.") }
            let pair = Array(tabs.prefix(2))
            return add(.split(pair[0].id, pair[1].id), "Show \(quoted(pair[0].title)) and \(quoted(pair[1].title)) side by side",
                       tabs: pair)
        }
    }

    public mutating func move(_ selector: TabSelector, toSpace name: String) -> String {
        guard context.allowsTabActions else { return refuse("Tab actions are turned off in Settings.") }
        guard let space = context.space(named: name) else {
            let names = context.spaces.map(\.name).joined(separator: ", ")
            return refuse("There's no Space named \(quoted(name)). Spaces: \(names).")
        }
        if let skipped = notAsked(.move) { return skipped }
        let moving = Set(plan.steps.flatMap { step -> [UUID] in
            if case .move(let ids, _) = step.action { return ids }
            return []
        })
        let resolved = resolve(selector)
        guard !resolved.isEmpty else { return noTabs(selector) }
        guard space.id != context.currentSpaceID else { return refuse("Those tabs are already in \(space.name).") }
        let tabs = resolved.filter { !moving.contains($0.id) }
        guard !tabs.isEmpty else { return "Already planned. Don't repeat it." }
        return add(.move(tabs.map(\.id), toSpace: space.id),
                   tabs.count == 1 ? "Move \(quoted(tabs[0].title)) to \(space.name)" : "Move \(tabs.count) tabs to \(space.name)",
                   tabs: tabs)
    }

    public mutating func switchSpace(_ name: String) -> String {
        guard context.allowsTabActions else { return refuse("Tab actions are turned off in Settings.") }
        guard let space = context.space(named: name) else {
            return refuse("There's no Space named \(quoted(name)).")
        }
        if let skipped = notAsked(.switchSpace) { return skipped }
        // "Go to devpost.com" isn't about Spaces: only switch when the request names the Space or says "space".
        let said = " \(PageControlMatcher.normalized(request)) "
        if !request.isEmpty, !said.contains(" space "), !said.contains(" spaces "),
           !said.contains(" \(PageControlMatcher.normalized(space.name)) ") {
            return "Skipped: the user didn't ask to change Space. Only do what they asked."
        }
        guard space.id != context.currentSpaceID else { return "\(space.name) is already the current Space." }
        return add(.switchSpace(space.id), "Go to the \(space.name) Space")
    }

    // MARK: Navigation

    /// An address opens it; anything else is searched for. Only web addresses: no files or scripts.
    public mutating func open(_ text: String, newTab: Bool) -> String {
        guard context.allowsTabActions else { return refuse("Tab actions are turned off in Settings.") }
        if let skipped = notAsked(.open) { return skipped }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let resolved = URLInputResolver.resolve(trimmed) else { return refuse("There was nothing to open.") }
        // After steps on a page ("…and start playing it, then go to devpost.com"), keep that page: open a new tab.
        let newTab = newTab || plan.steps.contains { $0.action.isPageAction }
        switch resolved {
        case .url(let url):
            guard ["http", "https"].contains(url.scheme?.lowercased()), let host = url.host(), !host.isEmpty else {
                return refuse("The assistant only opens web addresses.")
            }
            let shown = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            let site = TabSelector.siteName(of: host.lowercased())
            if plan.steps.contains(where: { step in
                guard case .open(let other, _) = step.action, let otherHost = other.host()?.lowercased() else { return false }
                return otherHost == host.lowercased() || (site != nil && TabSelector.siteName(of: otherHost) == site)
            }) {
                return "Already planned: \(shown). Don't repeat it."
            }
            searchedFor = nil
            return add(.open(url, newTab: newTab), newTab ? "Open \(shown) in a new tab" : "Go to \(shown)")
        case .search(let query):
            if let merged = searchOnOpenedSite(query) { return merged }
            searchedFor = query
            return add(.search(query, newTab: newTab), "Search for \(quoted(query))")
        }
    }

    /// "Open spotify.com and find X": when the last step opened a site with its own search and nothing was planned
    /// on it yet, that step becomes a search on the site.
    private mutating func searchOnOpenedSite(_ query: String) -> String? {
        guard let index = plan.steps.indices.last, case .open(let siteURL, let newTab) = plan.steps[index].action,
              siteURL.path().count <= 1, let bang = SiteSearch.bang(for: siteURL), let url = bang.url(for: query)
        else { return nil }
        let title = "Search \(bang.name) for \(quoted(query))" + (newTab ? " in a new tab" : "")
        plan.steps[index] = ActionStep(id: plan.steps[index].id, action: .open(url, newTab: newTab), title: title)
        searchedFor = query
        return "Planned: \(title). The user will see it before it happens."
    }

    public mutating func navigate(_ command: NavigationCommand) -> String {
        guard context.selectedTab?.url != nil else { return refuse("There's no page open.") }
        let kind: ActionGrounding.Kind = switch command {
        case .back: .back
        case .forward: .forward
        case .reload: .reload
        case .reader: .reader
        }
        if let skipped = notAsked(kind) { return skipped }
        switch command {
        case .back: return add(.goBack, "Go back")
        case .forward: return add(.goForward, "Go forward")
        case .reload: return add(.reload, "Reload the page")
        case .reader: return add(.reader, "Open the page in Reader")
        }
    }

    // MARK: On the page

    public mutating func click(_ target: String) -> String {
        if opensAnotherPage { return onLaterPage(target, purpose: .click) }
        guard let controls = pageControls() else { return pageUnavailable() }
        guard let control = PageControlMatcher.best(for: target, purpose: .click, in: controls) else {
            return refuse("There's no \(quoted(target)) on this page.")
        }
        let label = shortLabel(control.label)
        let title = control.kind == .link ? "Open the \(quoted(label)) link" : "Click \(quoted(label))"
        return add(.click(control), title)
    }

    public mutating func fill(_ field: String, text: String, submit: Bool) -> String {
        if opensAnotherPage { return onLaterPage(field, purpose: .fill, text: text, submit: submit) }
        guard let controls = pageControls() else { return pageUnavailable() }
        guard let control = PageControlMatcher.best(for: field, purpose: .fill, in: controls) else {
            return refuse("There's no field called \(quoted(field)) on this page.")
        }
        guard !control.isPrivateField else {
            return refuse("The assistant doesn't type into password, card or code fields. You can fill that one in yourself.")
        }
        let value = String(text.prefix(500))
        let label = control.label.isEmpty ? "the field" : quoted(shortLabel(control.label))
        let title = "Type \(quoted(shortLabel(value))) in \(label)" + (submit ? (control.form == .search ? " and search" : " and submit") : "")
        return add(.fill(control, text: value, submit: submit), title)
    }

    public mutating func scroll(to target: String) -> String {
        if opensAnotherPage { return onLaterPage(target, purpose: .scroll) }
        guard let controls = pageControls() else { return pageUnavailable() }
        guard let control = PageControlMatcher.best(for: target, purpose: .scroll, in: controls) else {
            return refuse("There's no \(quoted(target)) part on this page.")
        }
        return add(.scrollTo(control), "Scroll to \(quoted(shortLabel(control.label)))")
    }

    /// A step for the page an earlier step opens ("open spotify.com, then click Play"). It names what it wants;
    /// the window finds it once the page has loaded and checks it again (a "Play" that turns out to be "Buy"
    /// isn't pressed without a confirm).
    private mutating func onLaterPage(_ target: String, purpose: PageControlMatcher.Purpose, text: String = "",
                                      submit: Bool = false) -> String {
        guard context.allowsPageActions else { return refuse("Actions on pages are turned off in Settings.") }
        let target = AssistantPrompts.singleLine(target)
        guard !target.isEmpty else { return refuse("Say what to look for on the page.") }
        var control = PageControl.onLaterPage(target, purpose: purpose)
        if purpose == .click, let searched = searchedFor, Self.isGeneric(target, after: searched) {
            control.searchedFor = searched
        }
        let label = quoted(target)
        // Which page it's for, so the plan shows "on spotify.com" and a step on the wrong site is easy to spot.
        let place = laterSite.map { "on \($0)" } ?? "there"
        switch purpose {
        case .click:
            // "Click the song, then click Play": Play on the search result does both, and clicking the title
            // would open the song's own page where the search's Play isn't.
            if let searched = searchedFor, let last = plan.steps.last, case .click(let previous) = last.action,
               previous.isOnLaterPage, Self.onlyNames(previous.label, searched),
               !Self.onlyNames(target, searched) {
                plan.steps.removeLast()
            }
            // "Search Spotify for X" already ran the search: a "click Search" after it does nothing new.
            if control.form == .search || target.lowercased().contains("search"), lastStepIsSiteSearch {
                return "Already planned: the search runs when the page opens. Don't repeat it."
            }
            return add(.click(control), "Then click \(label) \(place)")
        case .fill:
            guard !control.isPrivateField else {
                return refuse("The assistant doesn't type into password, card or code fields. You can fill that one in yourself.")
            }
            let value = String(text.prefix(500))
            // "Open spotify.com, type X in search and search": Spotify's own search address does that in one step.
            if submit, control.form == .search, let merged = searchOnOpenedSite(value) { return merged }
            let ending = submit ? (control.form == .search ? " and search" : " and submit") : ""
            if submit { searchedFor = value }
            return add(.fill(control, text: value, submit: submit), "Then type \(quoted(value)) in \(label)\(ending) \(place)")
        case .scroll:
            // The model likes to scroll to "results" first; on a page that isn't open yet, only when asked.
            if !request.isEmpty, !request.lowercased().contains("scroll") {
                return "Skipped: the user didn't ask to scroll. Only do what they asked."
            }
            return add(.scrollTo(control), "Then scroll to \(label) \(place)")
        }
    }

    /// A short target after a search ("Play" after searching a song) is about the result, so the page's matcher
    /// also looks for what was searched. A target that already names something ("Everything On Fire") isn't.
    static func isGeneric(_ target: String, after searched: String) -> Bool {
        let words = Set(PageControlMatcher.normalized(target).split(separator: " "))
        let searchedWords = Set(PageControlMatcher.normalized(searched).split(separator: " "))
        return words.count <= 2 && words.isDisjoint(with: searchedWords)
    }

    /// Every word of `label` is from what was searched: it names the result itself ("everything on fire").
    static func onlyNames(_ label: String, _ searched: String) -> Bool {
        let words = Set(PageControlMatcher.normalized(label).split(separator: " "))
        let searchedWords = Set(PageControlMatcher.normalized(searched).split(separator: " "))
        return !words.isEmpty && words.isSubset(of: searchedWords)
    }

    /// The site the latest page-opening step goes to (spotify.com), or nil for a web search, back or forward.
    private var laterSite: String? {
        guard let step = plan.steps.last(where: { $0.action.opensPage }) else { return nil }
        switch step.action {
        case .open(let url, _):
            guard let host = url.host()?.lowercased() else { return nil }
            return SiteSearch.bare(host)
        default:
            return nil
        }
    }

    /// The last step is a search on a site ("Search Spotify for X"), made by `searchOnOpenedSite`.
    private var lastStepIsSiteSearch: Bool {
        guard let step = plan.steps.last, case .open = step.action else { return false }
        return step.title.hasPrefix("Search ")
    }

    // MARK: Helpers

    /// An earlier step loads another page, so page steps from here on are for that page.
    private var opensAnotherPage: Bool { plan.steps.contains { $0.action.opensPage } }

    private func pageControls() -> [PageControl]? { context.pageControls }

    private mutating func pageUnavailable() -> String {
        guard context.allowsPageActions else { return refuse("Actions on pages are turned off in Settings.") }
        return refuse("There's no page open. Say which site to open first.")
    }

    private mutating func add(_ action: BrowserAction, _ title: String, tabs: [ActionContext.Tab] = []) -> String {
        guard plan.steps.count < Self.maxSteps else { return "That's enough steps for one request." }
        if plan.steps.contains(where: { $0.action == action }) { return "Already planned: \(title)." }
        plan.steps.append(ActionStep(action: action, title: title, tabTitles: tabs.map { shortLabel($0.title) }))
        if action.isPageAction, action.pageControl?.isOnLaterPage == false { plan.pageTabID = context.selectedTab?.id }
        return "Planned: \(title). The user will see it before it happens."
    }

    /// Something it couldn't do: told to the model, and kept for the user in case nothing else works.
    private mutating func refuse(_ message: String) -> String {
        if !plan.problems.contains(message) { plan.problems.append(message) }
        return message
    }

    private mutating func note(_ message: String) {
        if !plan.notes.contains(message) { plan.notes.append(message) }
    }

    private mutating func noTabs(_ selector: TabSelector) -> String {
        let what = selector.matching.trimmingCharacters(in: .whitespaces)
        return refuse(what.isEmpty ? "No tabs match." : "No tabs match \(quoted(what)).")
    }

    private func quoted(_ text: String) -> String { "“\(shortLabel(text))”" }

    private func shortLabel(_ text: String) -> String {
        let single = text.split(whereSeparator: \.isNewline).joined(separator: " ").trimmingCharacters(in: .whitespaces)
        guard single.count > 40 else { return single.isEmpty ? "Untitled" : single }
        return String(single.prefix(39)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
