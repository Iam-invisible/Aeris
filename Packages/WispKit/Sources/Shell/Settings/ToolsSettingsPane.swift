import BrowserCore
import DesignSystem
import SwiftUI
import WebApps

/// Settings ▸ Tools: every tool's switch on one page, in the Mods store's groups. Click a tool for how to use it and
/// its options.
///
/// Why closed rows: the same switches used to be spread over three pages (Features, Power tools, Study) with every
/// option showing. Closed, the whole list can be read at a glance; search and links open the one you came for.
struct ToolsSettingsPane: View {
    let context: SettingsContext
    let navigation: SettingsNavigation
    @State private var open: Set<SettingsTool> = []
    @State private var removing: WebApp?
    @Environment(\.wispMotion) private var motion

    var body: some View {
        let settings = context.settings
        ScrollViewReader { proxy in
            Form {
                ForEach(ModToolGroup.allCases) { group in
                    Section {
                        ForEach(group.settingsTools) { tool in
                            SettingsToolRow(settings: settings, tool: tool, isOpen: open.contains(tool)) { toggle(tool) }
                            if open.contains(tool) {
                                ToolOptions(context: context, tool: tool, removing: $removing) { pane in
                                    navigation.pane = pane
                                }
                                .padding(.leading, SettingsToolRow.textInset)
                            }
                        }
                    } header: {
                        Text(group.settingsTitle)
                    }
                }
            }
            .formStyle(.wisp)
            .task(id: navigation.tool) { await reveal(with: proxy) }
        }
        .wispConfirm("Remove \(removing?.name ?? "this app")?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }),
                     message: "The app goes to the Trash, and its sign-ins and website data are deleted.",
                     confirm: "Remove", destructive: true) {
            guard let app = removing else { return }
            removing = nil
            settings.update { $0.webApps.removeAll { $0.id == app.id } }
            Task { await WebAppInstaller.remove(app) }
        }
    }

    private func toggle(_ tool: SettingsTool) {
        withMotion(motion) { open.formSymmetricDifference([tool]) }
    }

    /// Opens the tool a link or search asked for and brings it to the top.
    private func reveal(with proxy: ScrollViewProxy) async {
        guard let tool = navigation.tool else { return }
        open.insert(tool)
        // The rows need a layout pass before they can be scrolled to.
        try? await Task.sleep(for: .milliseconds(60))
        guard !Task.isCancelled else { return }
        // Just under the top, so the row's edge isn't cut off.
        withMotion(motion) { proxy.scrollTo(tool, anchor: UnitPoint(x: 0.5, y: 0.03)) }
        navigation.tool = nil // Asking for the same tool again works.
    }
}

/// A tool's row: icon, name, an ⓘ for what it does, its switch, and a chevron for its options. Anywhere but the switch opens
/// the options.
struct SettingsToolRow: View {
    let settings: SettingsStore
    let tool: SettingsTool
    let isOpen: Bool
    let toggleOpen: () -> Void

    private static let iconWidth: CGFloat = 22
    private static let spacing: CGFloat = 10
    private static let edge: CGFloat = 8
    /// How far the options sit in, to line up under the name.
    static let textInset = iconWidth + spacing

    var body: some View {
        let isOn = settings.settings.isOn(tool)
        HStack(spacing: 12) {
            Button(action: toggleOpen) {
                HStack(spacing: Self.spacing) {
                    Image(systemName: tool.systemImage)
                        .font(.system(size: 14))
                        .foregroundStyle(isOn ? .primary : .secondary)
                        .frame(width: Self.iconWidth)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(tool.displayName)
                        // A status stays in the row; what the tool does is behind the ⓘ.
                        if settings.settings.isWaitingForAssistant(tool) {
                            Text("Needs the Assistant, which is off.")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                }
                .padding(.vertical, Self.edge)
                .contentShape(Rectangle())
                .overlay(WispFocusRing(RoundedRectangle(cornerRadius: 6, style: .continuous)))
            }
            .buttonStyle(.plain)
            // The button reaches over the form's own padding to the row's edges: no dead strip between two tools.
            .padding(.vertical, -Self.edge)
            .accessibilityLabel("\(tool.displayName), options")
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            WispInfoButton(tool.summary, label: "About \(tool.displayName)")
            WispSwitch(tool.displayName, isOn: Binding(get: { settings.settings.isOn(tool) },
                                                       set: { on in settings.update { $0.set(tool, on: on) } }))
        }
        // On a view inside the row: the form takes its rows apart, and an id on the row itself can't be scrolled to.
        .background { Color.clear.id(tool) }
    }
}
