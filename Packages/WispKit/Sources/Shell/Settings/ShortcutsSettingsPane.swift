import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Shortcuts: pick the keys of the browser you're used to, then change any command's shortcut.
/// Taking a shortcut another command had removes it from that one, and says so.
struct ShortcutsSettingsPane: View {
    let settings: SettingsStore
    /// A note under one command's row: why a shortcut wasn't taken, or which command lost it.
    @State private var query = ""
    @State private var notice: (action: ShortcutAction, text: String)?

    private var map: ShortcutMap { settings.shortcuts }

    var body: some View {
        Form {
            Section {
                WispSegmentedPicker(selection: Binding(
                    get: { settings.settings.shortcutPreset },
                    set: { preset in
                        settings.update {
                            $0.shortcutPreset = preset
                            $0.ctrlTabBehavior = preset.ctrlTabBehavior
                        }
                        notice = nil
                    }), options: Array(ShortcutPreset.allCases)) { $0.displayName }
                .accessibilityLabel("Shortcut set")
                Text(settings.settings.shortcutPreset.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if map.hasCustomizations {
                    Button("Reset all to \(settings.settings.shortcutPreset.displayName)") {
                        settings.update { $0.customShortcuts = [] }
                        notice = nil
                    }
                }
            } header: {
                Text("Shortcut set")
            } footer: {
                Text("Picking a set also changes what Control-Tab does (Settings ▸ Tabs). Your own changes stay on top of any set.")
                Text("Click a shortcut and press new keys. Delete removes a shortcut. Standard macOS editing and app shortcuts stay reserved.")
            }
            Section {
                TextField("Find a browser action", text: $query)
            }
            ForEach(ShortcutAction.Group.allCases) { group in
                let actions = ShortcutAction.allCases.filter {
                    $0.group == group && (query.isEmpty || $0.title.localizedCaseInsensitiveContains(query))
                }
                if !actions.isEmpty {
                    Section(group.displayName) {
                        ForEach(actions) { row($0) }
                    }
                }
            }
        }
        .formStyle(.wisp)
    }

    private func row(_ action: ShortcutAction) -> some View {
        LabeledContent {
            HStack(spacing: 6) {
                if map.isCustomized(action) {
                    Button {
                        settings.update { $0.customShortcuts = map.resetting(action) }
                        notice = nil
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(.wispText)
                    .wispHelp("Use the \(settings.settings.shortcutPreset.displayName) shortcut")
                    .accessibilityLabel("Reset \(action.title)")
                }
                ShortcutRecorder(shortcut: map.shortcut(for: action)) { record($0, for: action) }
                    .fixedSize()
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title)
                if let notice, notice.action == action {
                    Text(notice.text)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func record(_ shortcut: KeyShortcut?, for action: ShortcutAction) {
        if let shortcut, let problem = ShortcutMap.problem(with: shortcut) {
            notice = (action, "\(shortcut.displayString) can't be used. \(problem.message)")
            return
        }
        let result = map.assigning(shortcut, to: action)
        settings.update { $0.customShortcuts = result.overrides }
        if let other = result.removedFrom, let shortcut {
            notice = (action, "\(shortcut.displayString) was removed from \(other.title.lowercasedFirst).")
        } else {
            notice = nil
        }
    }
}

private extension String {
    /// "Reopen closed tab" → "reopen closed tab", but keeps names like "Arc" or "Activity Monitor" as they are.
    var lowercasedFirst: String {
        let words = split(separator: " ")
        guard let first = words.first, words.count > 1 || first.count > 1,
              !["Activity", "Lightweight", "Space"].contains(String(first)) else { return self }
        return first.lowercased() + dropFirst(first.count)
    }
}
