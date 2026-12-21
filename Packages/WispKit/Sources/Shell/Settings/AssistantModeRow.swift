import BrowserCore
import DesignSystem
import SwiftUI

/// One assistant feature in Settings ▸ Tools: off, when I ask, or automatically, with a line saying what
/// that choice does. Shown under the Assistant switch while it's on.
struct AssistantModeRow: View {
    let settings: SettingsStore
    let tool: AssistantTool

    var body: some View {
        let mode = settings.settings.assistantModes[tool]
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.title)
                    Text(tool.explanation(for: mode))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } icon: {
                Image(systemName: tool.icon)
                    .foregroundStyle(mode == .off ? .secondary : .primary)
                    .frame(width: 22) // Symbols differ in width; the names should still line up.
            }
            Spacer(minLength: 0)
            WispMenuPicker(tool.title, selection: Binding(
                get: { settings.settings.assistantModes[tool] },
                set: { newMode in settings.update { $0.assistantModes[tool] = newMode } }),
                options: Array(tool.supportedModes), layout: .compact) { $0.displayName }
            .fixedSize()
        }
    }
}
