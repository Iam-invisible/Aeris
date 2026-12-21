import BrowserCore
import Passwords
import DesignSystem
import SwiftUI

/// Setup ▸ Passwords: whether Wisp saves and fills passwords, bringing them over from a CSV export, and a
/// word for people who already use a password manager's extension.
struct PasswordsStep: View {
    let settings: SettingsStore
    let passwords: () -> PasswordManager

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            FeatureToggle(settings: settings, feature: .passwords)
            if settings.settings.isEnabled(.passwords) {
                SetupGroup(title: "Bring your passwords",
                           footnote: "Export them from your old browser or password manager as a CSV file first. They're stored encrypted on this Mac.") {
                    PasswordImportButton(passwords: passwords())
                }
            }
            SetupGroup(title: "Use another password manager?",
                       footnote: "1Password, Bitwarden and others work through their Chrome extensions. Add yours in the Extensions step or later, and turn this off so only one offers to fill.") {
                EmptyView()
            }
        }
    }
}
