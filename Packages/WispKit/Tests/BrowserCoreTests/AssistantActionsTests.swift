import Foundation
import Testing
@testable import BrowserCore

@Suite("Assistant actions")
struct AssistantActionsTests {
    static let work = ActionContext.SpaceInfo(id: UUID(), name: "Work")
    static let home = ActionContext.SpaceInfo(id: UUID(), name: "Home")

    static func tab(_ title: String, _ url: String, selected: Bool = false, pinned: Bool = false, muted: Bool = false,
                    minutesAgo: Double = 0) -> ActionContext.Tab {
        ActionContext.Tab(id: UUID(), title: title, url: URL(string: url), isPinned: pinned, isMuted: muted,
                          isSelected: selected, lastActivated: Date(timeIntervalSince1970: 1_000_000 - minutesAgo * 60))
    }

    static let tabs = [
        tab("wisp/issues", "https://github.com/wisp/issues", minutesAgo: 50),
        tab("Lo-fi beats", "https://www.youtube.com/watch?v=1", minutesAgo: 5),
        tab("Pull request #12", "https://github.com/wisp/pull/12", selected: true, minutesAgo: 0),
        tab("A short", "https://youtu.be/abc", muted: true, minutesAgo: 30),
        tab("Gist", "https://gist.github.com/x", pinned: true, minutesAgo: 10),
        tab("Recipes", "https://cooking.example.com/soup", minutesAgo: 70),
    ]

    static func context(controls: [PageControl]? = nil, allowsTabs: Bool = true) -> ActionContext {
        ActionContext(tabs: tabs, spaces: [home, work], currentSpaceID: home.id, allowsTabActions: allowsTabs,
                      pageControls: controls)
    }

    // MARK: Tab selector

    @Test func selectsTabsBySite() {
        let youtube = TabSelector(matching: "YouTube").resolve(in: Self.tabs)
        #expect(youtube.map(\.title) == ["Lo-fi beats", "A short"])
        let github = TabSelector(matching: "github tabs").resolve(in: Self.tabs)
        #expect(github.map(\.title) == ["wisp/issues", "Pull request #12", "Gist"])
        let exact = TabSelector(matching: "github.com").resolve(in: Self.tabs)
        #expect(exact.count == 3)
        #expect(TabSelector(matching: "com").resolve(in: Self.tabs).isEmpty)
    }

    @Test func aSitesAddressAlsoFindsItsOtherHostsAndTitles() {
        let tabs = [Self.tab("About YouTube", "https://about.youtube/"), Self.tab("How YouTube Works", "https://www.youtube.com/howyoutubeworks/"),
                    Self.tab("A short", "https://youtu.be/x"), Self.tab("Docs", "https://docs.google.com/d"),
                    Self.tab("Search", "https://www.google.com/search?q=1")]
        #expect(TabSelector(matching: "youtube.com").resolve(in: tabs).count == 3)
        #expect(TabSelector(matching: "youtube").resolve(in: tabs).count == 3)
        #expect(TabSelector(matching: "docs.google.com").resolve(in: tabs).map(\.title) == ["Docs"])
        #expect(TabSelector(matching: "google").resolve(in: tabs).count == 2)
    }

    @Test func selectsMostRecentWhenCounted() {
        let lastTwo = TabSelector(matching: "github", count: 2).resolve(in: Self.tabs)
        #expect(lastTwo.map(\.title) == ["Pull request #12", "Gist"])
    }

    @Test func numbersWinAndBadNumbersFallBackToWords() {
        #expect(TabSelector(numbers: [6, 1, 6]).resolve(in: Self.tabs).map(\.title) == ["Recipes", "wisp/issues"])
        #expect(TabSelector(numbers: [0, 40], matching: "recipes").resolve(in: Self.tabs).map(\.title) == ["Recipes"])
    }

    @Test func currentAndAll() {
        #expect(TabSelector(matching: "this tab").resolve(in: Self.tabs).map(\.title) == ["Pull request #12"])
        #expect(TabSelector(matching: "all").resolve(in: Self.tabs).count == Self.tabs.count)
        #expect(TabSelector().resolve(in: Self.tabs).isEmpty)
    }

    @Test func theseTabsMeansThePickedOnes() {
        var tabs = Self.tabs
        tabs[0].isPicked = true
        tabs[5].isPicked = true
        #expect(TabSelector(matching: "these tabs").resolve(in: tabs).map(\.title) == ["wisp/issues", "Recipes"])
        #expect(TabSelector(matching: "these").resolve(in: Self.tabs).map(\.title) == ["Pull request #12"])
        let context = ActionContext(tabs: tabs, spaces: [Self.home, Self.work], currentSpaceID: Self.home.id)
        var builder = ActionPlanBuilder(context: context, request: "move these tabs to my Work Space")
        _ = builder.move(TabSelector(numbers: [2, 3], matching: "github"), toSpace: "Work")
        #expect(builder.plan.steps.first?.tabTitles == ["wisp/issues", "Recipes"])
        #expect(AssistantPrompts.actionInstructions(for: context).contains("6. Recipes — cooking.example.com (picked)"))
    }

    // MARK: Page controls

    static let controls = [
        PageControl(ref: 0, kind: .field, label: "Search products", inputType: "search", form: .search),
        PageControl(ref: 1, kind: .button, label: "Search", form: .search, isSubmit: true),
        PageControl(ref: 2, kind: .button, label: "Add to cart"),
        PageControl(ref: 3, kind: .button, label: "Buy now"),
        PageControl(ref: 4, kind: .link, label: "Customer reviews", href: "https://shop.example/r"),
        PageControl(ref: 5, kind: .section, label: "Customer reviews", isOnScreen: false),
        PageControl(ref: 6, kind: .field, label: "Email", inputType: "email", form: .other),
        PageControl(ref: 7, kind: .field, label: "Password", inputType: "password", form: .other),
        PageControl(ref: 8, kind: .field, label: "Name on card", autocomplete: "cc-name", form: .other),
        PageControl(ref: 9, kind: .button, label: "Sign up", form: .other, isSubmit: true),
    ]

    @Test func findsControlsByWhatTheySay() {
        #expect(PageControlMatcher.best(for: "Add to cart", purpose: .click, in: Self.controls)?.ref == 2)
        #expect(PageControlMatcher.best(for: "add to cart button", purpose: .click, in: Self.controls)?.ref == 2)
        #expect(PageControlMatcher.best(for: "buy", purpose: .click, in: Self.controls)?.ref == 3)
        #expect(PageControlMatcher.best(for: "the search box", purpose: .fill, in: Self.controls)?.ref == 0)
        #expect(PageControlMatcher.best(for: "email", purpose: .fill, in: Self.controls)?.ref == 6)
        #expect(PageControlMatcher.best(for: "reviews", purpose: .scroll, in: Self.controls)?.ref == 5)
        #expect(PageControlMatcher.best(for: "checkout", purpose: .click, in: Self.controls) == nil)
        #expect(PageControlMatcher.best(for: "Add to cart", purpose: .fill, in: Self.controls) == nil)
    }

    @Test func sensitiveControlsNeedAConfirm() {
        #expect(Self.controls[3].clickNeedsConfirmation) // Buy now
        #expect(Self.controls[9].clickNeedsConfirmation) // a sign-up form's submit button
        #expect(!Self.controls[1].clickNeedsConfirmation) // a search button
        #expect(!Self.controls[2].clickNeedsConfirmation) // Add to cart
        #expect(!Self.controls[4].clickNeedsConfirmation)
        #expect(PageControl(ref: 0, kind: .link, label: "Delete account").clickNeedsConfirmation)
        #expect(!PageControl(ref: 0, kind: .button, label: "Sender details").soundsSensitive)
    }

    @Test func privateFieldsAreRecognized() {
        #expect(Self.controls[7].isPrivateField)
        #expect(Self.controls[8].isPrivateField)
        #expect(PageControl(ref: 0, kind: .field, label: "CVV", inputType: "text").isPrivateField)
        #expect(!Self.controls[6].isPrivateField)
        #expect(!Self.controls[0].isPrivateField)
    }

    // MARK: Plan builder

    @Test func plansTabActions() {
        var builder = ActionPlanBuilder(context: Self.context())
        let reply = builder.tabs(.close, TabSelector(matching: "youtube"))
        #expect(reply.hasPrefix("Planned: Close 2 tabs"))
        _ = builder.tabs(.pin, TabSelector(numbers: [5, 6])) // the gist is already pinned
        _ = builder.move(TabSelector(matching: "github"), toSpace: "my work space")
        let steps = builder.plan.steps
        #expect(steps.map(\.title) == ["Close 2 tabs", "Pin “Recipes”", "Move 3 tabs to Work"])
        #expect(steps[0].tabTitles == ["Lo-fi beats", "A short"])
        #expect(steps[2].action == .move(Self.tabs.filter { $0.host.contains("github") }.map(\.id), toSpace: Self.work.id))
        #expect(builder.plan.highestRisk == .undoable)
    }

    @Test func repeatedStepsAreDroppedAndProblemsKept() {
        var builder = ActionPlanBuilder(context: Self.context())
        _ = builder.tabs(.close, TabSelector(matching: "youtube"))
        #expect(builder.tabs(.close, TabSelector(matching: "youtube")).hasPrefix("Already planned"))
        #expect(builder.move(TabSelector(matching: "github"), toSpace: "Play").contains("no Space named"))
        #expect(builder.plan.steps.count == 1)
        #expect(builder.plan.visibleNotes.isEmpty) // the step went through, so the failed try isn't shown
        var empty = ActionPlanBuilder(context: Self.context())
        _ = empty.tabs(.close, TabSelector(matching: "twitch"))
        #expect(empty.plan.visibleNotes == ["No tabs match “twitch”."])
    }

    @Test func sideBySidePairsWithTheCurrentTab() {
        var builder = ActionPlanBuilder(context: Self.context())
        _ = builder.tabs(.sideBySide, TabSelector(numbers: [6]))
        #expect(builder.plan.steps.first?.action == .split(Self.tabs[2].id, Self.tabs[5].id))
        var three = ActionPlanBuilder(context: Self.context())
        _ = three.tabs(.sideBySide, TabSelector(matching: "github", count: 3))
        #expect(three.plan.steps.count == 1)
        #expect(three.plan.notes == ["Split view shows two tabs at a time, so it shows the first two."])
    }

    @Test func opensOnlyWebAddresses() {
        var builder = ActionPlanBuilder(context: Self.context())
        _ = builder.open("www.apple.com", newTab: true)
        _ = builder.open("best soup recipes", newTab: false)
        #expect(builder.open("file:///etc/passwd", newTab: true).contains("only opens web addresses"))
        #expect(builder.plan.steps.map(\.title) == ["Open apple.com in a new tab", "Search for “best soup recipes”"])
        _ = builder.open("javascript:alert(1)", newTab: true)
        for step in builder.plan.steps {
            if case .open(let url, _) = step.action { #expect(["http", "https"].contains(url.scheme)) }
        }
    }

    @Test func plansPageActionsWithRisk() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls))
        _ = builder.fill("search box", text: "blue mug", submit: true)
        _ = builder.scroll(to: "reviews")
        _ = builder.click("Add to cart")
        _ = builder.click("buy now")
        let plan = builder.plan
        #expect(plan.steps.map(\.title) == ["Type “blue mug” in “Search products” and search", "Scroll to “Customer reviews”",
                                            "Click “Add to cart”", "Click “Buy now”"])
        #expect(plan.steps.map(\.risk) == [.safe, .safe, .safe, .confirm])
        #expect(plan.needsConfirmation)
        #expect(plan.automaticPrefix.count == 3)
        #expect(plan.pageTabID == Self.tabs[2].id)
    }

    @Test func submittingAFormThatIsntSearchNeedsAConfirm() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls))
        _ = builder.fill("email", text: "someone@example.com", submit: true)
        #expect(builder.plan.steps.first?.risk == .confirm)
        #expect(builder.plan.steps.first?.title == "Type “someone@example.com” in “Email” and submit")
    }

    @Test func neverTypesIntoPrivateFields() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls))
        let reply = builder.fill("password", text: "hunter2", submit: false)
        #expect(reply.contains("doesn't type into password"))
        #expect(builder.plan.isEmpty)
    }

    @Test func respectsTurnedOffModes() {
        var noPage = ActionPlanBuilder(context: Self.context(controls: nil))
        #expect(noPage.click("Add to cart") == "Actions on pages are turned off in Settings.")
        var noTabs = ActionPlanBuilder(context: Self.context(allowsTabs: false))
        #expect(noTabs.tabs(.close, TabSelector(matching: "all")) == "Tab actions are turned off in Settings.")
        #expect(noTabs.plan.isEmpty)
    }

    @Test func automaticPrefixStopsAtTheFirstConfirm() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls))
        _ = builder.click("buy now")
        _ = builder.tabs(.close, TabSelector(matching: "youtube"))
        #expect(builder.plan.automaticPrefix.isEmpty)
    }

    @Test func stepsTheRequestDidntAskForAreSkipped() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls), request: "click Add to cart")
        #expect(builder.tabs(.show, TabSelector(numbers: [1])).hasPrefix("Skipped"))
        #expect(builder.open("cart", newTab: false).hasPrefix("Skipped"))
        _ = builder.click("Add to cart")
        #expect(builder.plan.steps.map(\.title) == ["Click “Add to cart”"])
        var move = ActionPlanBuilder(context: Self.context(), request: "move this tab to Work and go there")
        _ = move.move(TabSelector(matching: "current"), toSpace: "Work")
        _ = move.switchSpace("Work")
        #expect(move.plan.steps.count == 2)
    }

    @Test func wordsBeatTheModelsNumbersUnlessTheUserGaveNumbers() {
        // The model said tabs 2, 3 and 5 but also "github.com"; the user never said numbers.
        var builder = ActionPlanBuilder(context: Self.context(), request: "move the github tabs to Work")
        _ = builder.move(TabSelector(numbers: [2, 3, 5], matching: "github.com"), toSpace: "Work")
        #expect(builder.plan.steps.first?.tabTitles == ["wisp/issues", "Pull request #12", "Gist"])
        var numbered = ActionPlanBuilder(context: Self.context(), request: "mute tab 2")
        _ = numbered.tabs(.mute, TabSelector(numbers: [2], matching: "youtube.com"))
        #expect(numbered.plan.steps.first?.tabTitles == ["Lo-fi beats"])
    }

    @Test func aNamedSiteKeepsTheModelToThatSitesTabs() {
        // Live: "move my YouTube tabs" came back as a GitHub tab by number plus one YouTube tab by title.
        var builder = ActionPlanBuilder(context: Self.context(), request: "move my YouTube tabs to the Work space")
        _ = builder.move(TabSelector(numbers: [1]), toSpace: "Work")
        _ = builder.move(TabSelector(matching: "Lo-fi beats"), toSpace: "Work")
        #expect(builder.plan.steps.map(\.tabTitles) == [["Lo-fi beats", "A short"]])
        // Live again: just the title of one of them, for "my YouTube tabs".
        var titled = ActionPlanBuilder(context: Self.context(), request: "move my YouTube tabs to the Work space")
        _ = titled.move(TabSelector(matching: "A short"), toSpace: "Work")
        #expect(titled.plan.steps.first?.tabTitles == ["Lo-fi beats", "A short"])
        // The model's count only counts when the user said how many.
        var counted = ActionPlanBuilder(context: Self.context(), request: "move my YouTube tabs to the Work space")
        _ = counted.move(TabSelector(numbers: [2], matching: "youtube", count: 1), toSpace: "Work")
        #expect(counted.plan.steps.first?.tabTitles == ["Lo-fi beats", "A short"])
        var lastTwo = ActionPlanBuilder(context: Self.context(), request: "pin my last two github tabs")
        _ = lastTwo.tabs(.pin, TabSelector(matching: "github", count: 2))
        #expect(lastTwo.plan.steps.first?.tabTitles == ["Pull request #12"]) // the gist, also recent, is already pinned
        // One tab of the site, by its title, when the request means one.
        var one = ActionPlanBuilder(context: Self.context(), request: "close the youtube tab called a short")
        _ = one.tabs(.close, TabSelector(matching: "A short"))
        #expect(one.plan.steps.first?.tabTitles == ["A short"])
        // "all" with a site named means all of that site, never every tab.
        var all = ActionPlanBuilder(context: Self.context(), request: "close all youtube tabs")
        _ = all.tabs(.close, TabSelector(matching: "all"))
        #expect(all.plan.steps.first?.tabTitles == ["Lo-fi beats", "A short"])
        // "this" means the current tab even when a site is named too, and "about" isn't a site's name.
        var current = ActionPlanBuilder(context: Self.context(), request: "pin this and close youtube")
        _ = current.tabs(.pin, TabSelector(matching: "current"))
        #expect(current.plan.steps.first?.tabTitles == ["Pull request #12"])
        let about = [Self.tab("Cats", "https://cats.example.com/"), Self.tab("About", "https://about.youtube.com/")]
        #expect(ActionGrounding.namedSiteTabs("close the tab about cats", in: about).tabs.isEmpty)
        #expect(ActionGrounding.namedSiteTabs("close my youtube tabs", in: about).tabs.map(\.title) == ["About"])
    }

    @Test func overlappingStepsArentPlannedTwice() {
        // Live: "close all YouTube tabs" planned "Close 2 tabs" and then "Close “How YouTube Works”" again.
        var builder = ActionPlanBuilder(context: Self.context(), request: "close all youtube tabs")
        _ = builder.tabs(.close, TabSelector(matching: "youtube"))
        #expect(builder.tabs(.close, TabSelector(matching: "lo-fi beats")).hasPrefix("Already planned"))
        #expect(builder.plan.steps.count == 1)
        var mixed = ActionPlanBuilder(context: Self.context())
        _ = mixed.tabs(.mute, TabSelector(numbers: [2]))
        _ = mixed.tabs(.mute, TabSelector(numbers: [2, 1]))
        #expect(mixed.plan.steps.map(\.title) == ["Mute “Lo-fi beats”", "Mute “wisp/issues”"])
        var moves = ActionPlanBuilder(context: Self.context())
        _ = moves.move(TabSelector(matching: "github"), toSpace: "Work")
        #expect(moves.move(TabSelector(numbers: [1]), toSpace: "Work").hasPrefix("Already planned"))
    }

    // MARK: Across pages

    static func blankContext(pageActions: Bool = true) -> ActionContext {
        ActionContext(tabs: [tab("New Tab", "about:blank", selected: true)], spaces: [home], currentSpaceID: home.id,
                      allowsPageActions: pageActions)
    }

    @Test func aRequestAcrossPagesBecomesOnePlan() {
        // From the app: this request made the model loop until its context was full.
        let request = "Go on to spotify.com and find a song called everything on fire by mia toakley and start playing it, then go on google and go to devpost.com."
        var builder = ActionPlanBuilder(context: Self.blankContext(), request: request)
        _ = builder.open("spotify.com", newTab: false)
        #expect(builder.open("spotify.com", newTab: true).hasPrefix("Already planned")) // once is enough
        _ = builder.open("everything on fire mia toakley", newTab: false) // becomes Spotify's own search
        _ = builder.click("Play")
        _ = builder.open("devpost.com", newTab: false)
        let steps = builder.plan.steps
        #expect(steps.map(\.title) == ["Search Spotify for “everything on fire mia toakley”", "Then click “Play” on spotify.com",
                                       "Open devpost.com in a new tab"]) // a new tab, so the song keeps playing
        #expect(steps[0].action == .open(URL(string: "https://open.spotify.com/search/everything%20on%20fire%20mia%20toakley")!, newTab: false))
        #expect(steps[1].action.pageControl?.isOnLaterPage == true)
        #expect(steps[1].risk == .safe)
        #expect(builder.plan.pageTabID == nil) // found on whichever tab the plan opened, not the one in front now
        #expect(builder.tabs(.show, TabSelector(matching: "New Tab")).hasPrefix("Skipped")) // the empty tab in front
        // Seen in the app: "Play" pressed Spotify's player bar (the last song) instead of the search result.
        // Then (logged in) a playlist row's save button. The step must still be a Play, and name the song.
        let wanted = steps[1].action.pageControl!
        #expect(wanted.label == "Play" && wanted.searchedFor == "everything on fire mia toakley")
        let page = [PageControl(ref: 1, kind: .button, label: "Play"),
                    PageControl(ref: 2, kind: .button, label: "Play Maia Toakley"),
                    PageControl(ref: 3, kind: .link, label: "Everything On Fire"),
                    PageControl(ref: 4, kind: .button, label: "Save Everything on Fire - Maia Toakley to Your Library"),
                    PageControl(ref: 5, kind: .button, label: "Play Everything On Fire by Maia Toakley")]
        func pick(_ controls: [PageControl]) -> Int? {
            PageControlMatcher.best(for: wanted.label, after: wanted.searchedFor, purpose: .click, in: controls)?.ref
        }
        #expect(pick(page) == 5)
        #expect(pick(Array(page.prefix(4))) == nil) // results not there yet: keep waiting

        // The model's other try in the app: scroll to the results, click the song's title, click Play, open
        // devpost.com, then "Go to the Home Space". Only the search, Play and devpost.com are what was asked.
        var again = ActionPlanBuilder(context: Self.blankContext(), request: request)
        _ = again.open("spotify.com", newTab: true)
        _ = again.open("everything on fire mia toakley", newTab: false)
        #expect(again.scroll(to: "results").hasPrefix("Skipped"))
        _ = again.click("everything on fire mia toakley")
        _ = again.click("play")
        _ = again.open("devpost.com", newTab: true)
        #expect(again.switchSpace("Home").hasPrefix("Skipped"))
        #expect(again.plan.steps.map(\.title) == ["Search Spotify for “everything on fire mia toakley” in a new tab",
                                                  "Then click “play” on spotify.com", "Open devpost.com in a new tab"])
    }

    @Test func typingInASitesSearchUsesItsOwnSearch() {
        // What the model also tried: open the site, type in its search box, then press Search.
        var builder = ActionPlanBuilder(context: Self.blankContext(), request: "open spotify.com, find everything on fire and play it")
        _ = builder.open("spotify.com", newTab: true)
        _ = builder.fill("search", text: "everything on fire", submit: true)
        #expect(builder.click("search").hasPrefix("Already planned"))
        _ = builder.click("play")
        #expect(builder.plan.steps.map(\.title) == ["Search Spotify for “everything on fire” in a new tab",
                                                    "Then click “play” on spotify.com"])
        // A site Wisp doesn't know the search of keeps the typing step, and says which site it's on.
        var other = ActionPlanBuilder(context: Self.blankContext(), request: "open devpost.com and search hackathons")
        _ = other.open("devpost.com", newTab: false)
        _ = other.fill("search", text: "hackathons", submit: true)
        #expect(other.plan.steps.map(\.title) == ["Go to devpost.com", "Then type “hackathons” in “search” and search on devpost.com"])
    }

    @Test func stepsOnALaterPageAreJudgedByTheirWords() {
        var builder = ActionPlanBuilder(context: Self.blankContext())
        _ = builder.open("shop.example", newTab: false)
        _ = builder.fill("search", text: "mug", submit: true)
        _ = builder.click("Buy now")
        _ = builder.fill("card number", text: "4242", submit: false)
        #expect(builder.plan.steps.map(\.risk) == [.safe, .safe, .confirm])
        #expect(builder.plan.problems.contains { $0.contains("password, card or code") })
        // Without a page or a step that opens one, there's nothing to click.
        var nothing = ActionPlanBuilder(context: Self.blankContext())
        #expect(nothing.click("Play").contains("no page open"))
        var off = ActionPlanBuilder(context: Self.blankContext(pageActions: false))
        _ = off.open("spotify.com", newTab: false)
        #expect(off.click("Play").contains("turned off"))
    }

    @Test func understandsTryAgain() {
        #expect(ActionDetection.isRetry("try again"))
        #expect(ActionDetection.isRetry("yah do that again"))
        #expect(ActionDetection.isRetry("Yes, go ahead please"))
        #expect(ActionDetection.isRetry("again!"))
        #expect(!ActionDetection.isRetry("try again later with the other tab"))
        #expect(!ActionDetection.isRetry("what does again mean"))
        #expect(ActionDetection.isAction("play everything on fire on spotify"))
    }

    // MARK: Running a plan

    static func shoppingPlan() -> ActionPlan {
        var builder = ActionPlanBuilder(context: context(controls: controls))
        _ = builder.fill("search box", text: "mug", submit: true)
        _ = builder.click("buy now")
        _ = builder.scroll(to: "reviews")
        return builder.plan
    }

    @Test func runStopsBeforeAConfirmStep() {
        var run = ActionRun(plan: Self.shoppingPlan())
        #expect(run.next() == nil) // not started
        run.start()
        let first = run.next()
        #expect(first?.title.hasPrefix("Type") == true)
        run.record(first!, .done)
        #expect(run.next() == nil)
        #expect(run.stepAwaitingConfirm?.title == "Click “Buy now”")
        run.confirm()
        let buy = run.next()
        #expect(buy?.title == "Click “Buy now”")
        run.record(buy!, .done)
        let scroll = run.next()
        run.record(scroll!, .done)
        #expect(run.next() == nil)
        #expect(run.phase == .finished)
    }

    @Test func stoppingAtTheConfirmSkipsTheRest() {
        var run = ActionRun(plan: Self.shoppingPlan())
        run.start()
        run.record(run.next()!, .done)
        _ = run.next()
        run.cancel()
        #expect(run.phase == .finished)
        #expect(run.outcomes.values.filter { $0 == .skipped }.count == 2)
    }

    @Test func aFailedPageStepSkipsTheLaterPageSteps() {
        var builder = ActionPlanBuilder(context: Self.context(controls: Self.controls))
        _ = builder.click("add to cart")
        _ = builder.scroll(to: "reviews")
        _ = builder.tabs(.pin, TabSelector(matching: "recipes"))
        var run = ActionRun(plan: builder.plan)
        run.start()
        run.record(run.next()!, .failed("The page changed, so “Add to cart” wasn't clicked."))
        let pin = run.next()
        #expect(pin?.title == "Pin “Recipes”")
        #expect(run.failures == ["The page changed, so “Add to cart” wasn't clicked."])
    }

    @Test func undoComesBackNewestFirstOnce() {
        var builder = ActionPlanBuilder(context: Self.context())
        _ = builder.tabs(.close, TabSelector(matching: "youtube"))
        var run = ActionRun(plan: builder.plan)
        run.start()
        let step = run.next()!
        let first = ActionUndo.setPinned([UUID()], false)
        let second = ActionUndo.moveBack(tabID: UUID(), spaceID: UUID(), index: 0)
        run.record(step, .done, undo: [first, second])
        _ = run.next()
        #expect(run.canUndo)
        #expect(run.takeUndo() == [second, first])
        #expect(run.phase == .undone)
        #expect(run.takeUndo().isEmpty)
    }

    @Test func cancellingBeforeRunningDoesNothing() {
        var run = ActionRun(plan: Self.shoppingPlan())
        run.cancel()
        #expect(run.phase == .cancelled)
        #expect(!run.canUndo)
    }

    // MARK: Detection and prompt

    @Test func detectsRequestsToAct() {
        for text in ["close all YouTube tabs", "Please move these tabs to my Work Space", "can you click Add to cart",
                     "open my last three GitHub tabs side by side", "scroll to the reviews", "go back",
                     "fill this search box with blue mugs and submit", "Find the cheapest of these and pin it"] {
            #expect(ActionDetection.isAction(text), "\(text)")
        }
        for text in ["what is this page about?", "how do bridges work", "summarize this", "show me how to cook rice",
                     "find out who wrote this", "pin", ""] {
            #expect(!ActionDetection.isAction(text), "\(text)")
        }
    }

    @Test func instructionsListTabsAndSpaces() {
        let text = AssistantPrompts.actionInstructions(for: Self.context(controls: Self.controls))
        #expect(text.contains("Current Space: Home"))
        #expect(text.contains("Other Spaces: Work"))
        #expect(text.contains("3. Pull request #12 — github.com (current)"))
        #expect(text.contains("5. Gist — gist.github.com (pinned)"))
        #expect(text.contains("4. A short — youtu.be (muted)"))
        #expect(text.contains("The current page is “Pull request #12”"))
    }
}
