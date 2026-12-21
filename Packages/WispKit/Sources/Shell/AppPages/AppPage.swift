import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Wisp's own pages (Settings, History, Activity Monitor, Clean up, the Mods store, Archived tabs, Rewind, About), shown in the browser window's page card in place of
/// the web page, with the sidebar still beside them.
///
/// Why: separate windows made these feel bolted on, and they piled up behind the browser. In the page card they
/// look and move like the rest of Wisp, close with Escape or ⌘W, and go away when you pick a tab. Nothing is made
/// until a page is opened.
enum AppPage: Equatable, Sendable {
    case canvas, liveTabs, studentDesk, privacyCenter
    case settings, history, activity, cleaner, mods, archive, rewind, about

    var title: String {
        switch self {
        case .settings: "Settings"
        case .history: "History"
        case .activity: "Activity Monitor"
        case .cleaner: "Clean up"
        case .mods: "Mods"
        case .archive: "Archived tabs"
        case .rewind: "Rewind"
        case .privacyCenter: "Privacy Center"
        case .studentDesk: "Student Desk"
        case .canvas: "Canvas"
        case .liveTabs: "Live Tabs"
        case .about: "About \(Brand.name)"
        }
    }
}

/// What the app pages need from the app, handed to every window by `AppController`. Each is made on first use.
@MainActor
struct AppPageServices {
    /// What Settings edits and the app actions it can ask for.
    let settings: () -> SettingsContext
    /// The history list and Clear History.
    let history: () -> HistoryPageContext
    /// The shared Activity Monitor model. Sampling runs only while a window shows the page.
    let activity: () -> ActivityMonitorModel
    let activityShown: () -> Void
    let activityHidden: () -> Void
    /// Clean up's shared model; it measures only while the page is open.
    let cleaner: () -> CleanerModel
    /// What Rewind can do to the windows.
    let rewind: () -> RewindActions
}

@MainActor
struct HistoryPageContext {
    let library: Library
    let settings: SettingsStore
    let clear: () -> Void
}

extension BrowserWindowModel {
    /// Opens Settings where `feature`'s options are, with its row open if that's the Tools page.
    func showSettings(for feature: BrowserFeature) {
        showAppPage(.settings, pane: feature.settingsPane, tool: .feature(feature))
    }

    /// Opens one of Wisp's pages in this window (Settings at `pane`, if given, with `tool` open on the Tools page).
    func showAppPage(_ page: AppPage, pane: SettingsPane? = nil, tool: SettingsTool? = nil) {
        if let pane {
            settingsNavigation.pane = pane
            settingsNavigation.tool = pane == .tools ? tool : nil
        }
        guard appPage != page else { return }
        if commandBar.isPresented { dismissCommandBar() }
        closePeek()
        // Keys go to the page, not the web page hidden under it.
        hostWindow?.makeFirstResponder(nil)
        withMotion(motion) { appPage = page }
    }

    func closeAppPage() {
        guard appPage != nil else { return }
        withMotion(motion) { appPage = nil }
    }

    /// Escape closes the page, unless you're typing in one of its fields or recording a shortcut.
    func closeAppPageForEscape() -> Bool {
        guard appPage != nil else { return false }
        let responder = hostWindow?.firstResponder
        if let text = responder as? NSTextView, !text.string.isEmpty { return false }
        if responder is NSButton { return false }
        closeAppPage()
        return true
    }
}

/// The page card showing one of Wisp's pages: the same rounded card as a web page, with a close button.
struct AppPageCard: View {
    let model: BrowserWindowModel
    let page: AppPage
    @Environment(\.wispLightweight) private var lightweight
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let borderless = model.settings.settings.borderless
        let shape = RoundedRectangle(cornerRadius: borderless ? 0 : 10, style: .continuous)
        content
            .buttonStyle(.wispSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                AppPageCloseButton { model.closeAppPage() }
                    .padding(10)
            }
            .background(shape.fill(sage ? WispSage.page(scheme) : Color(nsColor: .textBackgroundColor))
                .wispShadow(radius: 10, y: 3, opacity: borderless ? 0 : 0.09))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(borderless ? 0 : lightweight ? 0.1 : 0.06), lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityLabel(page.title)
    }

    @ViewBuilder
    private var content: some View {
        if let services = model.appPageServices {
            switch page {
            case .settings: SettingsView(context: services.settings(), navigation: model.settingsNavigation)
            case .history:
                let history = services.history()
                AppPageScaffold(title: page.title) {
                    HistoryView(library: history.library, settings: history.settings,
                                open: { model.open($0); model.closeAppPage() },
                                clear: history.clear, allowsRecall: !model.isPrivate && !model.isLockedOut &&
                                    model.panicCover == nil && model.assistantMode(.pageQuestions) != .off)
                }
            case .activity:
                AppPageScaffold(title: page.title) {
                    ActivityMonitorView(model: services.activity())
                        .onAppear(perform: services.activityShown)
                        .onDisappear(perform: services.activityHidden)
                }
            case .cleaner:
                CleanerView(model: services.cleaner(), window: { [weak model] in model?.hostWindow })
            case .mods:
                ModStoreView(settings: model.settings,
                             openSettings: { [weak model] feature in model?.showSettings(for: feature) })
            case .archive:
                if let archive = model.tabArchive {
                    AppPageScaffold(title: page.title) { ArchivedTabsPage(model: model, archive: archive) }
                }
            case .rewind:
                RewindPage(window: model, actions: services.rewind())
            case .privacyCenter:
                AppPageScaffold(title: page.title) { PrivacyCenter(model: model, state: model.privacy) }
            case .studentDesk:
                if model.canUseBoards {
                    StudentDesk(model: model, file: SpaceBoards.planner(model.spaceID)).id(model.spaceID)
                }
            case .canvas, .liveTabs:
                if model.canUseBoards {
                    if page == .canvas {
                        SpaceCanvas(model: model, file: SpaceBoards.canvas(model.spaceID)).id(model.spaceID)
                    } else {
                        AppPageScaffold(title: page.title) {
                            LiveTabsView(model: model, file: SpaceBoards.live(model.spaceID), sidebar: false)
                                .padding(.horizontal, 24).id(model.spaceID)
                        }
                    }
                }
            case .about: AboutView(settings: model.settings)
            }
        }
    }
}

/// A page's title in the brand type above its content, with room on the right for the close button.
struct AppPageScaffold<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            WispPageTitle(title)
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 24)
                .padding(.top, 18)
                .padding(.bottom, 10)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// A small round ✕ in the page's corner.
struct AppPageCloseButton: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.primary.opacity(hovering ? 0.1 : 0.05)))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .wispHelp("Close (Esc)")
        .accessibilityLabel("Close")
    }
}

/// The search field Wisp's pages share (Settings, History, Archived tabs): `WispSearchField`.
struct AppPageSearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        WispSearchField(prompt, text: $text)
    }
}
