import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// Wisp ▸ About Wisp: the icon, the name in the brand type, the version and one line about what Wisp is.
///
/// Why not the standard About panel: it can't use the brand type or motif, and About is one of the few places
/// people look at the brand on purpose. Shown as a page in the browser window (`AppPage`).
struct AboutView: View {
    let settings: SettingsStore

    var body: some View {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "—"
        let build = info["CFBundleVersion"] as? String ?? "—"
        ZStack {
            WispStreamlines(tint: WispPalette.line, count: 9, strength: 0.6)
            VStack(spacing: 8) {
                WispMark(size: 112, drawsIn: true)
                    .environment(\.wispMotion, settings.settings.motion)
                Text(Brand.name)
                    .wispDisplayFont(28)
                Text("A fast, light browser for your Mac.")
                    .font(.wispTagline(14))
                    .foregroundStyle(.secondary)
                Text("Version \(version) (\(build))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(.top, 6)
                Text("Built on the WebKit that ships with macOS.")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .environment(\.wispLightweight, settings.settings.lightweightMode)
    }
}
