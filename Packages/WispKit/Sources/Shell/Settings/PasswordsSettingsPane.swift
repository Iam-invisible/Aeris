import AppKit
import BrowserCore
import DesignSystem
import Passwords
import SwiftUI
import UniformTypeIdentifiers

/// Settings ▸ Passwords: the saved logins, locked until Touch ID (or the Mac's password) opens them, with
/// leaked, weak and reused warnings, verification codes, CSV import and export, and the sites never to save for.
/// Leaving the pane locks it again.
struct PasswordsSettingsPane: View {
    let settings: SettingsStore
    let passwords: PasswordManager
    @State private var unlocked = false
    @State private var query = ""
    @State private var filter = LoginFilter.all
    @Environment(\.wispMotion) private var motion
    @State private var editing: SavedLogin?
    @State private var exportMessage: String?

    var body: some View {
        Form {
            Section {
                FeatureToggle(settings: settings, feature: .passwords,
                              more: "Using 1Password, Bitwarden or another password manager's extension instead? Turn this off so only one offers to fill.")
            }
            if let problem = passwords.problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
            if unlocked {
                // Above the list: with hundreds of logins, a section below it is never seen.
                if !passwords.logins.isEmpty {
                    LeakCheckSection(passwords: passwords) { withMotion(motion) { filter = .leaked } }
                }
                loginsSection
                neverSection
            } else {
                Section {
                    VStack(spacing: 10) {
                        Image(systemName: "lock.fill").font(.system(size: 28)).foregroundStyle(WispPalette.ink)
                        Text("Your passwords are locked").wispTitleFont(15)
                        Button("Unlock…") { Task { await unlock() } }
                            .buttonStyle(.wispPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
            }
            Section("Move passwords") {
                PasswordImportButton(passwords: passwords)
                LabeledContent("Export all passwords to a CSV file") {
                    Button("Export…") { Task { await export() } }
                        .disabled(passwords.isLoaded && passwords.logins.isEmpty)
                }
                if let exportMessage { Text(exportMessage).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .formStyle(.wisp)
        .onDisappear { unlocked = false; editing = nil }
        .wispSheet(item: $editing) { login in
            LoginEditorSheet(login: login, isNew: !passwords.logins.contains { $0.id == login.id },
                             save: { edited in Task { await passwords.save(edited) } },
                             delete: { id in Task { await passwords.delete([id]) } },
                             timesLeaked: { passwords.timesLeaked(password: $0) })
        }
    }

    private var loginsSection: some View {
        let report = PasswordStrength.report(passwords.logins)
        let leaked = Set(passwords.logins.filter { passwords.timesLeaked($0) != nil }.map(\.id))
        let counts: [LoginFilter: Int] = [.leaked: leaked.count, .weak: report.weak.count, .reused: report.reused.count]
        // A choice with nothing in it is left out, unless it's the one showing (its last login was just fixed).
        let filters = LoginFilter.allCases.filter { $0 == .all || $0 == filter || counts[$0, default: 0] > 0 }
        let shown = filtered(passwords.logins, report: report, leaked: leaked)
        return Section {
            WispSearchField("Search passwords", text: $query)
            if filters.count > 1 {
                WispSegmentedPicker(selection: $filter, options: filters) { option in
                    option == .all ? option.title : "\(option.title) (\(counts[option, default: 0]))"
                }
            }
            if shown.isEmpty {
                Text(emptyText).foregroundStyle(.secondary)
            }
            // A status, not an explanation, so it stays in the card rather than behind Settings' ⓘ.
            let warnings = [leaked.isEmpty ? nil : "\(leaked.count) leaked",
                            report.weak.isEmpty ? nil : "\(report.weak.count) weak",
                            report.reused.isEmpty ? nil : "\(report.reused.count) reused"].compactMap { $0 }
            if !warnings.isEmpty {
                Label("\(warnings.joined(separator: ", ")). Change them on their sites, then update them here.",
                      systemImage: "exclamationmark.triangle")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            ForEach(shown) { login in
                Button { editing = login } label: { row(login, report: report) }
                    .buttonStyle(.plain)
            }
            Button("Add Password…") { editing = SavedLogin(host: "", username: "", password: "") }
        } header: {
            Text("Saved passwords")
        }
    }

    private func row(_ login: SavedLogin, report: PasswordStrength.Report) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(.tint).frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(login.host).lineLimit(1)
                Text(login.username.isEmpty ? "No username" : login.username)
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if login.otpAuth != nil {
                Image(systemName: "lock.rotation").foregroundStyle(.secondary).wispHelp("Has verification codes")
            }
            if let times = passwords.timesLeaked(login) {
                badge("Leaked", color: .red)
                    .wispHelp("Seen \(times.formatted()) times in data breaches")
            }
            if report.weak.contains(login.id) { badge("Weak") }
            if report.reused.contains(login.id) { badge("Reused") }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func badge(_ text: String, color: Color = .orange) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.2)))
            .foregroundStyle(color)
    }

    @ViewBuilder
    private var neverSection: some View {
        let sites = passwords.neverSaveSites.sorted()
        if !sites.isEmpty {
            Section("Never saved for these sites") {
                ForEach(sites, id: \.self) { site in
                    LabeledContent(site) {
                        Button("Remove") { Task { await passwords.removeNeverSave(site) } }
                            .buttonStyle(.wispLink)
                    }
                }
            }
        }
    }

    private var emptyText: String {
        if passwords.logins.isEmpty { return "No saved passwords yet." }
        if !query.isEmpty { return "No matches." }
        return switch filter {
        case .all: "No matches."
        case .leaked: "No leaked passwords left."
        case .weak: "No weak passwords left."
        case .reused: "No reused passwords left."
        }
    }

    private func filtered(_ logins: [SavedLogin], report: PasswordStrength.Report, leaked: Set<UUID>) -> [SavedLogin] {
        let words = query.lowercased().split(separator: " ").map(String.init)
        return logins
            .filter { login in
                switch filter {
                case .all: true
                case .leaked: leaked.contains(login.id)
                case .weak: report.weak.contains(login.id)
                case .reused: report.reused.contains(login.id)
                }
            }
            .filter { login in words.allSatisfy { login.host.contains($0) || login.username.lowercased().contains($0) } }
            .sorted { ($0.host, $0.username.lowercased()) < ($1.host, $1.username.lowercased()) }
    }

    private func unlock() async {
        guard await OwnerCheck.confirm("show your saved passwords") else { return }
        await passwords.load()
        unlocked = passwords.isLoaded
    }

    private func export() async {
        guard await OwnerCheck.confirm("export your saved passwords") else { return }
        await passwords.load()
        guard passwords.isLoaded else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Passwords.csv"
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.message = "The file isn't encrypted: anyone who opens it can read your passwords. Delete it once you've imported it."
        guard await panel.begin() == .OK, let url = panel.url else { return }
        do {
            try Data(passwords.exportCSV().utf8).write(to: url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            exportMessage = "Exported \(passwords.logins.count) passwords."
        } catch {
            exportMessage = "Couldn't write the file."
        }
    }
}

/// Which saved logins the Passwords pane lists: all, or only the ones with a warning to fix.
enum LoginFilter: CaseIterable, Hashable {
    case all, leaked, weak, reused

    var title: String {
        switch self {
        case .all: "All"
        case .leaked: "Leaked"
        case .weak: "Weak"
        case .reused: "Reused"
        }
    }
}

/// "Import passwords from a CSV file…" with the result underneath. Used in Settings and in setup.
struct PasswordImportButton: View {
    let passwords: PasswordManager
    @State private var message: String?
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Import passwords from a CSV file")
                    Text("Exported from Chrome, Safari, Firefox, 1Password, Bitwarden or LastPass.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Import…") { Task { await importFile() } }.disabled(busy)
            }
            if let message { Text(message).font(.caption).foregroundStyle(.secondary) }
        }
    }

    private func importFile() async {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText]
        panel.allowsMultipleSelection = false
        guard await panel.begin() == .OK, let url = panel.url else { return }
        busy = true
        defer { busy = false }
        guard let text = try? String(contentsOf: url, encoding: .utf8) else {
            message = "Couldn't read that file."
            return
        }
        do {
            let summary = try await passwords.importCSV(text)
            var parts = ["\(summary.added) added"]
            if summary.updated > 0 { parts.append("\(summary.updated) updated") }
            if summary.unchanged > 0 { parts.append("\(summary.unchanged) already saved") }
            if summary.skipped > 0 { parts.append("\(summary.skipped) skipped") }
            message = "From \(summary.format): \(parts.joined(separator: ", ")). You can delete the CSV file now."
        } catch PasswordCSV.Failure.unknownColumns {
            message = "That file doesn't look like a password export."
        } catch PasswordCSV.Failure.empty {
            message = "That file has no passwords in it."
        } catch {
            message = "Couldn't open your saved passwords."
        }
    }
}
