import Assistant
import BrowserCore
import DesignSystem
import SwiftUI
import WebApps

/// What opens under a tool on the Tools page: how to use it, then its options while it's on.
struct ToolOptions: View {
    let context: SettingsContext
    let tool: SettingsTool
    /// The web app to confirm removing. The page asks, so the question outlives the app's row.
    @Binding var removing: WebApp?
    /// Opens another settings section, for tools whose options fill a page of their own.
    let openPane: (SettingsPane) -> Void

    private var settings: SettingsStore { context.settings }

    var body: some View {
        Text(howTo)
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        if settings.settings.isOn(tool) { options }
    }

    @ViewBuilder
    private var options: some View {
        let current = settings.settings
        switch tool {
        case .feature(.reader):
            WispMenuPicker("Font", selection: settings.binding(\.readerStyle.font), options: Array(ReaderStyle.Font.allCases)) { $0.displayName }
            WispMenuPicker("Colors", selection: settings.binding(\.readerStyle.theme), options: Array(ReaderStyle.Theme.allCases)) { $0.displayName }
            WispMenuPicker("Text size", selection: settings.binding(\.readerStyle.textSize), options: Array(ReaderStyle.textSizes)) { "\(Int($0)) pt" }
        case .feature(.darkMode):
            WispMenuPicker("Make websites dark", selection: settings.binding(\.darkPages), options: Array(DarkPagesMode.allCases)) { $0.displayName }
            ForEach(current.darkPagesOffSites.sorted(), id: \.self) { site in
                LabeledContent(site) {
                    Button("Remove") { settings.update { $0.darkPagesOffSites.remove(site) } }
                        .buttonStyle(.wispLink)
                }
            }
        case .feature(.media): MediaHelperRows(settings: settings)
        case .feature(.passwords): paneLink("Saved passwords", .passwords)
        case .feature(.bangs): paneLink("Your own bangs", .search)
        case .feature(.vpn): paneLink("VPN options", .privacy)
        case .feature(.assistant): AssistantToolOptions(settings: settings)
        case .feature(.boosts): if let store = context.boosts() { CalmPresetsGallery(boosts: store) }
        case .feature(.mods): ModsSettingsSection(settings: settings)
        case .feature(.focus): FocusToolOptions(settings: settings, tracker: context.siteTime())
        case .feature(.pageWatch): if let store = context.pageWatches() { PageWatchList(store: store) }
        case .feature(.webApps): WebAppRows(apps: current.webApps, removing: $removing)
        case .feature(.sideApps): SideAppsSettings(settings: settings)
        case .feature(.miniPlayer): MiniPlayerToolOptions(settings: settings, miniPlayer: context.miniPlayer)
        case .feature(.notes):
            Toggle("Keep clipboard history", isOn: settings.binding(\.clipboardHistory))
            Toggle("Highlight text on pages (H)", isOn: settings.binding(\.conveniences.highlights))
        case .feature(.quiz), .feature(.explainSimply): assistantNote
        case .feature(.lectureMode): LectureSpeedRows(settings: settings)
        case .feature(.studySessions): StudySessionToolOptions(settings: settings, studyTools: context.studyTools)
        case .helper(.citations):
            WispMenuPicker("Style", selection: settings.binding(\.conveniences.citationStyle),
                           options: Array(CitationStyle.allCases)) { $0.displayName }
        case .helper(.dueDates):
            WispMenuPicker("Add them to", selection: settings.binding(\.conveniences.dueDateTarget),
                           options: Array(DueDateTarget.allCases)) { $0.displayName }
        case .helper(.rewind):
            WispMenuPicker("Keep moments for", selection: settings.binding(\.conveniences.rewindKeep),
                           options: Array(RewindKeep.allCases)) { $0.displayName }
        case .feature(.translate), .feature(.screenshots), .feature(.askBar),
             .helper(.readingPositions), .helper(.liveText), .helper(.knownIdeas):
            EmptyView()
        }
    }

    /// Quiz me and Explain simply do nothing without the Assistant: one click turns on what's missing.
    @ViewBuilder
    private var assistantNote: some View {
        if settings.settings.isWaitingForAssistant(tool) {
            LabeledContent("Needs the Assistant") {
                Button("Turn on") { settings.update { $0.set(tool, on: true) } }
            }
        } else if let message = AssistantAvailability.status.message {
            Label(message, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.secondary)
        }
    }

    private func paneLink(_ title: String, _ pane: SettingsPane) -> some View {
        LabeledContent(title) {
            Button("Open \(pane.displayName)") { openPane(pane) }.buttonStyle(.wispLink)
        }
    }

    /// Where the tool is and anything worth knowing before using it.
    private var howTo: String {
        let keys = settings.shortcuts
        return switch tool {
        case .feature(.reader):
            "Show Reader with \(keys.keys(for: .reader) ?? "View ▸ Show Reader"), or the page button in the address bar, on pages with an article."
        case .feature(.darkMode):
            "Turn it off for one site from View ▸ Dark Mode for Websites. Sites listed here stay as they are."
        case .feature(.translate):
            "Pages are translated on your Mac by Apple's translation. The first time, macOS may download the language."
        case .feature(.screenshots):
            keys.keys(for: .screenshotArea).map { "File ▸ Take Screenshot, or \($0) to drag over part of a page." } ?? "File ▸ Take Screenshot."
        case .feature(.media):
            "Choose View ▸ Mute Tab, or View ▸ Sound Mixer… to set each tab's volume."
        case .feature(.passwords):
            "Turning this off keeps your saved passwords; nothing is filled or saved. Turn it off if you use another password manager's extension, so only one offers to fill."
        case .feature(.bangs):
            "Type one before or after your search in the command bar. Typing just \"!w\" lists the ones that match."
        case .feature(.assistant):
            "Apple Intelligence runs on your Mac (macOS 26 or later). For chat and page summaries, you can also choose Claude through Claude Code or ChatGPT through the Codex CLI. Switching starts a new chat. Private windows and all other tools stay on your Mac."
        case .feature(.askBar):
            "Type a question in the command bar and pick Ask. Turning this on turns on the Assistant too."
        case .feature(.notes):
            "Show notes with \(keys.keys(for: .notes) ?? "View ▸ Show Notes"), or choose View ▸ Discreet Notes for a small, see-through card over the page. Clipboard history keeps text you copy in \(Brand.name) until you quit, skipping passwords and codes; matches show in the command bar. Select text and press H to highlight it; highlights come back when you return and are listed in Notes ▸ Highlights."
        case .feature(.pageWatch):
            "Open a page, choose View ▸ Watch Part of Page… and click a price or label. \(Brand.name) checks it about once an hour without keeping the tab open, and sends a notification when it changes."
        case .feature(.webApps):
            "Open a site, then File ▸ Make Web App. Each app keeps its own sign-ins and opens links to other sites in \(Brand.name)."
        case .feature(.sideApps):
            "Click + in the bar at the window's edge, or choose View ▸ Add Page to Side Apps. Side apps use your sign-ins and stay out of History."
        case .feature(.boosts):
            "Open a site, then \(keys.hint("View ▸ Boost This Site", for: .boost)). Boosts are saved on this Mac."
        case .feature(.focus):
            "Start with \(keys.hint("View ▸ Focus", for: .focus)). Blocked sites show a reminder with a way to open them anyway."
        case .feature(.quiz):
            "Choose View ▸ Quiz Me on This Page, or open Reader first to quiz on just the article. Saved cards are kept per Space and come back when they're due (View ▸ Review Cards)."
        case .feature(.explainSimply):
            "Select a passage, right-click it and choose Explain Simply. It explains; it won't write your assignments."
        case .feature(.lectureMode):
            "On a video page, choose View ▸ Lecture Notes. Notes are saved per video and show in Notes ▸ Videos."
        case .feature(.studySessions):
            "Start one with View ▸ Start Study Session. Distracting sites are the ones under Focus mode. Only daily totals are kept, for 12 weeks, on this Mac."
        case .feature(.miniPlayer):
            "Shows in the sidebar while Spotify plays, in a tab (open.spotify.com) or in the Spotify app (in the tab bar with compact tabs). Right-click it to change the look. For the Spotify app, macOS asks once to let \(Brand.name) control it."
        case .feature(.vpn):
            "Switch it from the Tools menu or the shield at the bottom of the sidebar. It covers your whole Mac, not only \(Brand.name)."
        case .feature(.mods):
            "Get mods from the store; installed ones are in the Mods menu to turn on and off. Filters and each kind of sound are one at a time. Sounds are made on your Mac, and ambience only plays while \(Brand.name) is in front."
        case .helper(.readingPositions):
            "Long pages offer to take you back. Spots are kept for 60 days on this Mac."
        case .helper(.liveText):
            "Right-click a picture and choose Select Text in Image."
        case .helper(.knownIdeas):
            "Save flashcards, highlight short phrases or use Explain Simply, and \(Brand.name) underlines those ideas wherever you meet them. Rest the pointer on one to see where you learned it. Type / and choose What's New to Me Here for the rest. It all stays on this Mac: sites can't see what you know, and private windows and sensitive sites are left alone."
        case .helper(.rewind):
            "Choose History ▸ Rewind, or type / and choose Rewind, then slide to a moment. Moments stay on this Mac, without passwords or anything else you typed into sites. Private windows are never kept, and clearing history clears them too. Turning this off deletes them."
        case .helper(.citations):
            "Type / in the command bar and choose Cite This Page, or use the page menu."
        case .helper(.dueDates):
            "On Canvas, Google Classroom and syllabus pages, \(Brand.name) offers to add assignments to \(settings.settings.conveniences.dueDateTarget.displayName), and the sidebar counts down to the next one. macOS asks once for access."
        }
    }
}

/// A small title over a set of options inside an open tool ("Daily site limits" under Focus mode), with a line saying
/// how they work.
struct ToolOptionHeading: View {
    let title: String
    let detail: String

    init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.semibold)
            Text(detail)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
