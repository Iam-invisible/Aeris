import BrowserCore
import DesignSystem
import SwiftUI

/// Settings ▸ Import: bring bookmarks, history, open tabs and extensions over from another browser.
struct ImportSettingsPane: View {
    let importer: BrowserImportModel

    var body: some View {
        Form {
            Section {
                BrowserImportView(importer: importer)
                    .padding(.vertical, 4)
            } header: {
                Text("Import from another browser")
            } footer: {
                Text("\(Brand.name) copies what you choose and never changes the other browser. Bookmarks and pages you already have are skipped. Extensions are added fresh from the Chrome Web Store.")
            }
        }
        .formStyle(.wisp)
    }
}
