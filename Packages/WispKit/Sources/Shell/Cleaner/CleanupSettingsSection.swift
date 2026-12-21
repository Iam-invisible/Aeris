import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Privacy: the way to Clean up, for people who look for "clear cookies" in Settings first.
struct CleanupSettingsSection: View {
    let open: () -> Void

    var body: some View {
        Section {
            LabeledContent {
                Button("Clean up…", action: open)
            } label: {
                Text("Cache, cookies and site data")
                Text("See how much \(Brand.name) keeps, and clear what you pick")
            }
        } header: {
            Text("Clean up")
        }
    }
}
