import Foundation
import BrowserCore
import Passwords
import DesignSystem
import Observation

/// The screens of setup, in order.
enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome, importing, places, layout, look, motion, spaces, privacy, performance, search, tools, extensions, passwords, shortcuts, panic, defaultBrowser, tour

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .welcome: "Welcome to \(Brand.name)"
        case .importing: "Bring your stuff over"
        case .places: "What are you using \(Brand.name) for?"
        case .layout: "Where should tabs go?"
        case .look: "Make it yours"
        case .motion: "How lively should it feel?"
        case .spaces: "Spaces for different things"
        case .privacy: "Privacy"
        case .performance: "Speed and memory"
        case .search: "Search"
        case .tools: "Pick your tools"
        case .extensions: "Extensions"
        case .passwords: "Passwords"
        case .shortcuts: "Keyboard shortcuts"
        case .panic: "A panic button"
        case .defaultBrowser: "Make \(Brand.name) your browser"
        case .tour: "A few things to know"
        }
    }

    var subtitle: String {
        switch self {
        case .welcome: "A light browser for studying, building and everything in between."
        case .places: "Pick one or both. Each gets a Space that looks and works the part. You can change it any time."
        case .importing: "Bookmarks, history, open tabs and extensions. Nothing in the other browser changes."
        case .layout: "Vertical tabs in a sidebar, or compact tabs above or below the page. You can switch any time."
        case .look: "Pick a color for your first Space, and light or dark."
        case .motion: "Animations follow this everywhere. macOS's Reduce Motion always wins."
        case .spaces: "Keep work, personal and projects apart. A Space can even keep its own logins."
        case .privacy: "\(Brand.name) blocks ads, trackers and cookie pop-ups for you. It's all on your Mac."
        case .performance: "Tabs you aren't using can sleep, so lots of tabs don't slow your Mac down."
        case .search: "What the command bar searches with."
        case .tools: "Start with what fits you. Add or remove anything later in the Mods store."
        case .extensions: "Chrome extensions work in \(Brand.name). Add a few now, or later from the Chrome Web Store."
        case .passwords: "\(Brand.name) can save and fill your passwords and verification codes, locked with Touch ID."
        case .shortcuts: "Use the keys you already know. You can change any shortcut later in Settings."
        case .panic: "One key hides every tab and shows something calm. Press it again and everything's back."
        case .defaultBrowser: "Links from other apps will open here."
        case .tour: "You can change everything later in Settings."
        }
    }

    /// Steps that show the live window preview beside their controls.
    var showsPreview: Bool { [.layout, .look, .motion, .spaces].contains(self) }
}

/// Where setup is. Each step changes the real settings as you go, so there's nothing to "apply" at the end.
@MainActor
@Observable
final class OnboardingModel {
    private(set) var step: OnboardingStep
    /// True when moving forward (the step slides in from the right).
    private(set) var forward = true
    /// Opened again from Settings: there's no welcome screen, and finishing just closes it.
    let isRerun: Bool
    let settings: SettingsStore
    let importer: BrowserImportModel
    /// The full-screen intro plays first: the welcome screen holds still until it hands over.
    var waitsForIntro = false
    /// The flight reached the sky. Present the mark and setup controls over the moving sky.
    var cameFromIntro = false
    /// The tools step has set a new person's starting tools (once per setup; going back keeps their picks).
    @ObservationIgnored private var startedTools = false
    /// Recommended or imported extensions ticked in the Extensions step.
    var chosenExtensions: Set<String> = []
    @ObservationIgnored let finish: (_ skippedSetup: Bool) -> Void
    /// Asks before deleting a Space, then closes its tabs everywhere (imported tabs may already be in it).
    @ObservationIgnored let deleteSpace: (Space) -> Void
    /// Saved passwords, for the Passwords step's import (made when first asked for).
    @ObservationIgnored let passwords: () -> PasswordManager

    init(settings: SettingsStore, importer: BrowserImportModel, isRerun: Bool,
         passwords: @escaping () -> PasswordManager,
         deleteSpace: @escaping (Space) -> Void, finish: @escaping (_ skippedSetup: Bool) -> Void) {
        self.settings = settings
        self.importer = importer
        self.isRerun = isRerun
        self.deleteSpace = deleteSpace
        self.passwords = passwords
        self.finish = finish
        step = isRerun ? .importing : .welcome
    }

    /// Steps shown in the progress dots (not the welcome screen).
    var progressSteps: [OnboardingStep] { OnboardingStep.allCases.filter { $0 != .welcome } }
    var isLastStep: Bool { step == OnboardingStep.allCases.last }
    var canGoBack: Bool { step.rawValue > (isRerun ? OnboardingStep.importing : OnboardingStep.welcome).rawValue }

    func next() {
        guard let next = OnboardingStep(rawValue: step.rawValue + 1) else { return finish(false) }
        go(to: next)
    }

    func back() {
        guard canGoBack, let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        go(to: previous)
    }

    func go(to target: OnboardingStep) {
        if target == .tools { startTools() }
        forward = target.rawValue > step.rawValue
        withExpressiveMotion(settings.settings.motion) { step = target }
    }

    /// The first time a new person reaches "Pick your tools": only the everyday tools stay on, plus the pack that
    /// matches the Spaces they picked (Study → Student, Dev → Work). Setup opened again from Settings changes nothing
    /// until you pick, so an existing browser keeps every tool it has.
    private func startTools() {
        guard !isRerun, !startedTools else { return }
        startedTools = true
        settings.update { current in
            current.startWithEverydayTools()
            if current.spaces.contains(where: { $0.place == .study }) { current.choose(.student, true) }
            if current.spaces.contains(where: { $0.place == .dev }) { current.choose(.work, true) }
        }
    }
}
