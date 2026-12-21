import AppKit
import Boosts
import BrowserCore
import DesignSystem
import Extensions
import MiniPlayer
import Passwords
import Shields
import SwiftUI

/// What Settings works with: the stores it edits and the app actions it can ask for.
@MainActor
struct SettingsContext {
    let settings: SettingsStore
    let shields: ShieldsService
    let stats: ShieldsStatsStore
    /// The memory gauge and battery estimate (Speed & Memory).
    let performance: PerformanceState
    /// Daily site limits' counts (Tools), while a limit is set.
    let siteTime: () -> SiteTimeTracker?
    /// Page watch's store, if there are watches (Tools).
    let pageWatches: () -> PageWatchStore?
    /// Boosts, for the calm presets gallery (Tools).
    let boosts: () -> BoostStore?
    /// The study tools, if they were used (Tools).
    var studyTools: () -> StudyTools? = { nil }
    /// The Spotify mini player while it's on, so Tools can offer to connect to the Spotify app.
    var miniPlayer: () -> SpotifyPlayer? = { nil }
    /// Proton VPN while its feature is on (Privacy).
    var vpn: () -> ProtonVPN? = { nil }
    let extensions: ExtensionsService
    let importer: BrowserImportModel
    /// Saved passwords (made when first asked for).
    let passwords: () -> PasswordManager
    /// Opens a page in a browser window (the store, an extension's options).
    let openURL: (URL) -> Void
    /// Asks before deleting a Space, then closes its tabs everywhere.
    let deleteSpace: (Space) -> Void
    /// Shows the welcome screen and setup again.
    let runSetup: () -> Void
    /// History, for the page-words count in Privacy.
    var library: Library?
    /// Opens Clean up (Privacy's "Clean up…").
    var openCleaner: () -> Void = {}
}

/// The section Settings shows, kept outside the view so the app can open Settings at a section.
@MainActor
@Observable
final class SettingsNavigation {
    var pane: SettingsPane = .general
    /// The tool to open on the Tools page, until the page has shown it.
    var tool: SettingsTool?
}

/// Settings as a page in the browser window: a quiet list of sections (with a search field that finds any
/// setting) beside the section's settings. Opened with ⌘, or the sidebar's gear; see `AppPage`.
struct SettingsView: View {
    let context: SettingsContext
    @Bindable var navigation: SettingsNavigation
    @State private var query = ""

    var body: some View {
        HStack(spacing: 0) {
            sidebar
                .frame(width: 200)
            WispDivider(.vertical)
            SettingsPaneView(pane: navigation.pane, navigation: navigation, context: context)
                .id(navigation.pane)
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 10) {
            WispPageTitle("Settings")
                .accessibilityAddTraits(.isHeader)
                .padding(.horizontal, 8)
            AppPageSearchField(prompt: "Search", text: $query)
            results
        }
        .padding(.horizontal, 10)
        .padding(.top, 18)
    }

    @ViewBuilder
    private var results: some View {
        let found = SettingsCatalog.search(query)
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            ScrollView {
                VStack(spacing: 1) {
                    ForEach(SettingsPane.allCases) { pane in
                        SettingsSectionRow(pane: pane, isSelected: navigation.pane == pane) {
                            navigation.pane = pane
                            navigation.tool = nil
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        } else if found.isEmpty {
            Text("No settings match.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(8)
            Spacer()
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(found) { entry in
                        Button {
                            navigation.pane = entry.pane
                            navigation.tool = entry.tool
                            query = ""
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.title).font(.system(size: 13))
                                Text(entry.pane.displayName).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

/// One section in Settings' list: a monochrome icon and its name, with a soft highlight when selected.
private struct SettingsSectionRow: View {
    let pane: SettingsPane
    let isSelected: Bool
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.wispSage) private var sage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                SettingsPaneTile(pane: pane, size: 16)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                Text(pane.displayName)
                    .font(.system(size: 13, weight: isSelected ? .medium : .regular))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(isSelected && sage ? WispSage.selection(scheme)
                      : Color.primary.opacity(isSelected ? 0.08 : hovering ? 0.04 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One section's settings.
struct SettingsPaneView: View {
    let pane: SettingsPane
    let navigation: SettingsNavigation
    let context: SettingsContext

    var body: some View {
        VStack(spacing: 0) {
            SettingsPaneHeader(pane: pane)
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder
    private var content: some View {
        Group {
            switch pane {
            case .general: GeneralSettingsPane(context: context)
            case .appearance: AppearanceSettingsPane(settings: context.settings)
            case .tabs: TabsSettingsPane(settings: context.settings)
            case .shortcuts: ShortcutsSettingsPane(settings: context.settings)
            case .spaces: SpacesSettingsPane(settings: context.settings, deleteSpace: context.deleteSpace)
            case .search: SearchSettingsPane(settings: context.settings)
            case .tools: ToolsSettingsPane(context: context, navigation: navigation)
            case .passwords: PasswordsSettingsPane(settings: context.settings, passwords: context.passwords())
            case .privacy:
                Form {
                    ShieldsSettingsSection(settings: context.settings, shields: context.shields, stats: context.stats)
                    PrivacySettingsSection(settings: context.settings)
                    SitePermissionsSection(settings: context.settings)
                    ForgetOnCloseSection(settings: context.settings)
                    LockSettingsSection(settings: context.settings)
                    ProxySettingsSection(settings: context.settings)
                    SiteHardeningSection(settings: context.settings)
                    ReadingPrivacySection(settings: context.settings, library: context.library)
                    VPNSettingsSection(settings: context.settings, vpn: context.vpn)
                    CleanupSettingsSection(open: context.openCleaner)
                    PanicSettingsSection(settings: context.settings)
                }
                    .formStyle(.wisp)
            case .extensions:
                Form { ExtensionsSettingsSection(service: context.extensions, openURL: context.openURL) }
                    .formStyle(.wisp)
            case .performance: PerformanceSettingsPane(settings: context.settings, performance: context.performance)
            case .importing: ImportSettingsPane(importer: context.importer)
            }
        }
        // The page card is the background: no gray behind the grouped sections.
        .scrollContentBackground(.hidden)
        // Each section's explanation sits behind an ⓘ beside its header, so the pages read at a glance.
        .environment(\.wispFormFooters, .info)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

/// The section's name above its settings, quietly, with room on the right for the page's close button.
private struct SettingsPaneHeader: View {
    let pane: SettingsPane
    var body: some View {
        Text(pane.displayName)
            .font(.system(size: 20, weight: .regular))
            .tracking(-0.7)
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 28)
            .padding(.trailing, 48)
            .padding(.top, 20)
            .padding(.bottom, 2)
    }
}
