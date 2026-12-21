import AppKit
import Assistant
import BrowserCore
import DesignSystem
import MiniPlayer
import SwiftUI
import WebApps

/// The Assistant's options: each part's mode, then what it remembers about you.
struct AssistantToolOptions: View {
    let settings: SettingsStore

    var body: some View {
        if let message = AssistantAvailability.status.message {
            Label(message, systemImage: "exclamationmark.circle").font(.callout).foregroundStyle(.secondary)
        }
        WispMenuPicker("Chat answers from", selection: settings.binding(\.chatEngine), options: ChatEngine.allCases,
                       subtitle: settings.settings.chatEngine.missingClient?.instructions
                           ?? settings.settings.chatEngine.footnote) { $0.displayName }
        Toggle("Orb in the page's corner", isOn: settings.binding(\.assistantOrb))
        ForEach(AssistantTool.allCases) { AssistantModeRow(settings: settings, tool: $0) }
        if AssistantMemoryRows.isVisible(settings) { AssistantMemoryRows() }
    }
}

/// Focus mode's options: how long, the sites it blocks, and daily site limits.
struct FocusToolOptions: View {
    let settings: SettingsStore
    /// Daily site limits' counts, while a limit is set.
    let tracker: SiteTimeTracker?
    @State private var newSite = ""

    var body: some View {
        let current = settings.settings
        WispMenuPicker("Focus for", selection: settings.binding(\.focusDuration), options: Array(FocusDuration.allCases)) { $0.displayName }
        Toggle("Block distracting sites while focusing", isOn: settings.binding(\.focusBlocksSites))
        if current.focusBlocksSites {
            ForEach(current.focusSites, id: \.self) { site in
                LabeledContent(site) {
                    Button("Remove") { settings.update { $0.focusSites.removeAll { $0 == site } } }
                        .buttonStyle(.wispLink)
                }
            }
            HStack {
                TextField("Add a site", text: $newSite, prompt: Text("example.com"))
                    .wispField()
                    .onSubmit(addSite)
                Button("Add", action: addSite)
                    .disabled(FocusBlocklist.normalizedSite(newSite) == nil)
            }
        }
        SiteLimitRows(settings: settings, tracker: tracker)
    }

    private func addSite() {
        guard let site = FocusBlocklist.normalizedSite(newSite) else { return }
        settings.update { if !$0.focusSites.contains(site) { $0.focusSites.append(site) } }
        newSite = ""
    }
}

/// The web apps made so far, to open, find or remove.
struct WebAppRows: View {
    let apps: [WebApp]
    @Binding var removing: WebApp?

    var body: some View {
        if apps.isEmpty {
            Text("No web apps yet.").foregroundStyle(.secondary)
        }
        ForEach(apps) { app in
            let location = WebAppInstaller.location(of: app)
            LabeledContent {
                HStack(spacing: 12) {
                    if let location {
                        Button("Open") { WebAppInstaller.open(app) }.buttonStyle(.wispLink)
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([location]) }
                            .buttonStyle(.wispLink)
                    }
                    Button("Remove") { removing = app }.buttonStyle(.wispLink)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.name)
                    Text(location == nil ? "Not found: it may have been deleted" : (app.startURL.host() ?? ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The Spotify mini player's look, and connecting to the Spotify app.
struct MiniPlayerToolOptions: View {
    let settings: SettingsStore
    let miniPlayer: () -> SpotifyPlayer?

    var body: some View {
        HStack(spacing: 12) {
            Text("Look")
            Spacer(minLength: 8)
            WispSegmentedPicker(selection: settings.binding(\.miniPlayerStyle),
                                options: Array(MiniPlayerStyle.allCases)) { $0.displayName }
                .frame(maxWidth: 260)
                .accessibilityLabel("Look")
        }
        // Offered here, once, instead of as a card in the sidebar: the sidebar only shows a song.
        if let player = miniPlayer(), player.canConnect {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Text("Connect to the Spotify app")
                    WispInfoButton("See what's playing and skip songs from the sidebar.")
                }
                Spacer(minLength: 8)
                Button("Connect") { player.connect() }
            }
        }
    }
}
