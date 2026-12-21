import BrowserCore
import DesignSystem
import SwiftUI

/// Shown once on the new-tab page to people who chose "Start browsing": the two setup steps that matter
/// most, importing and making Wisp the default browser. Dismissing it is permanent.
struct SetupTip: View {
    let settings: SettingsStore
    let openImport: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "sparkles")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Make yourself at home").font(.system(size: 13, weight: .semibold))
                Text("Bring over bookmarks, history and tabs, and open links from other apps here.")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button("Import…") {
                dismiss()
                openImport()
            }
            DefaultBrowserButton()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(.wispText)
            .wispHelp("Don't show this again")
            .accessibilityLabel("Dismiss")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: 620)
        .wispSurface(cornerRadius: 14)
    }

    private func dismiss() {
        withMotion(settings.settings.motion) { settings.update { $0.showsSetupTip = false } }
    }
}
