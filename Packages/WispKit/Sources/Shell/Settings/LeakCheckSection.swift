import BrowserCore
import DesignSystem
import Passwords
import SwiftUI

/// Settings ▸ Passwords ▸ Leaked passwords: a button that looks the saved passwords up in Have I Been Pwned's
/// list, and what it found. Shown only while the passwords are unlocked.
struct LeakCheckSection: View {
    let passwords: PasswordManager
    /// Narrows the list below to the leaked logins.
    var showLeaked: (() -> Void)? = nil

    var body: some View {
        Section {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Check for leaked passwords")
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(leakedCount > 0 || passwords.leakCheck == .failed ? Color.red : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if leakedCount > 0, let showLeaked {
                        Button(leakedCount == 1 ? "Show it" : "Show them", action: showLeaked)
                            .buttonStyle(.wispLink)
                            .font(.caption)
                    }
                }
                Spacer(minLength: 0)
                if passwords.leakCheck == .checking {
                    ProgressView().controlSize(.small)
                } else {
                    Button(passwords.leakCheck == .notChecked ? "Check Now" : "Check Again") {
                        Task { await passwords.checkForLeaks() }
                    }
                    .disabled(passwords.logins.isEmpty)
                }
            }
        } header: {
            Text("Leaked passwords")
        } footer: {
            Text("\(Brand.name) looks your passwords up in Have I Been Pwned's list of passwords from data breaches. It never sends a password: only the first 5 characters of a scrambled copy (its SHA-1 hash) go out, and the match is made on this Mac. It checks only when you ask.")
        }
    }

    private var leakedCount: Int {
        passwords.logins.filter { passwords.timesLeaked($0) != nil }.count
    }

    private var status: String {
        switch passwords.leakCheck {
        case .notChecked: return "See if any of your passwords appeared in a data breach."
        case .checking: return "Checking…"
        case .failed: return "Couldn't reach Have I Been Pwned. Check your connection and try again."
        case .checked(let date):
            var text = switch leakedCount {
            case 0: "None of your passwords appear in known data breaches."
            case 1: "1 password appears in data breaches. Change it on its site, then here."
            default: "\(leakedCount) passwords appear in data breaches. Change them on their sites, then here."
            }
            let when = Date.now.timeIntervalSince(date) < 60 ? "just now" : date.formatted(.relative(presentation: .named))
            text += " Checked \(when)."
            let changed = passwords.loginsChangedSinceLeakCheck
            if changed > 0 { text += changed == 1 ? " 1 password changed since." : " \(changed) passwords changed since." }
            return text
        }
    }
}
