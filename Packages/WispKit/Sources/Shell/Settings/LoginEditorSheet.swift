import AppKit
import BrowserCore
import DesignSystem
import SwiftUI

/// One saved login, opened from Settings ▸ Passwords: edit the site, username, password and notes, copy
/// them, set up verification codes, or delete it. The pane is already unlocked, so the password shows on
/// request without asking again.
struct LoginEditorSheet: View {
    @State private var login: SavedLogin
    let isNew: Bool
    let save: (SavedLogin) -> Void
    let delete: (UUID) -> Void
    /// How often a password was seen in data breaches, from the last leaked-password check (nil if not found).
    let timesLeaked: (String) -> Int?
    @Environment(\.wispDismiss) private var dismiss
    @State private var showsPassword = false
    @State private var setupKey = ""
    @State private var setupProblem: String?
    @State private var confirmsDelete = false

    init(login: SavedLogin, isNew: Bool, save: @escaping (SavedLogin) -> Void, delete: @escaping (UUID) -> Void,
         timesLeaked: @escaping (String) -> Int? = { _ in nil }) {
        _login = State(initialValue: login)
        self.isNew = isNew
        self.save = save
        self.delete = delete
        self.timesLeaked = timesLeaked
        _showsPassword = State(initialValue: isNew)
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    LabeledContent("Website") {
                        TextField("Website", text: $login.host, prompt: Text("example.com"))
                            .wispField()
                            .frame(maxWidth: 240)
                    }
                    LabeledContent("Username") {
                        HStack(spacing: 4) {
                            TextField("Username", text: $login.username)
                                .wispField()
                            copyButton(login.username, concealed: false)
                        }
                        .frame(maxWidth: 240)
                    }
                    LabeledContent("Password") {
                        Group {
                            if showsPassword {
                                TextField("Password", text: $login.password).font(.body.monospaced())
                            } else {
                                SecureField("Password", text: $login.password)
                            }
                        }
                        .wispField()
                        .frame(maxWidth: 180)
                        Button { showsPassword.toggle() } label: {
                            Image(systemName: showsPassword ? "eye.slash" : "eye")
                        }
                        .buttonStyle(.wispText)
                        .wispHelp(showsPassword ? "Hide password" : "Show password")
                        copyButton(login.password, concealed: true)
                    }
                    if !login.password.isEmpty, timesLeaked(login.password) != nil {
                        Label("This password appeared in data breaches. Change it on the site.", systemImage: "exclamationmark.octagon")
                            .font(.caption).foregroundStyle(.red)
                    } else if !login.password.isEmpty, PasswordStrength.isWeak(login.password) {
                        Label("This password is easy to guess.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                    Button("Use a Strong Password") {
                        login.password = PasswordGenerator.strong()
                        showsPassword = true
                    }
                    .buttonStyle(.wispLink)
                }
                Section("Verification codes") { codeSection }
                Section("Notes") {
                    TextField("Notes", text: $login.notes, axis: .vertical)
                        .lineLimit(2...5)
                        .padding(.vertical, 5)
                        .wispField()
                }
            }
            .formStyle(.wisp)
            HStack {
                if !isNew {
                    Button("Delete…", role: .destructive) { confirmsDelete = true }
                        .buttonStyle(.wispDestructive)
                }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") {
                    login.host = Self.cleanHost(login.host)
                    save(login)
                    dismiss()
                }
                .buttonStyle(.wispPrimary)
                .keyboardShortcut(.defaultAction)
                .disabled(Self.cleanHost(login.host).isEmpty || login.password.isEmpty)
            }
            .padding(16)
        }
        // Fits inside the smallest Settings window; the form scrolls.
        .frame(width: 440, height: 420)
        .wispConfirm("Delete the password for \(login.host)?", isPresented: $confirmsDelete,
                     message: "You can't undo this.", confirm: "Delete", destructive: true) {
            delete(login.id)
            dismiss()
        }
    }

    @ViewBuilder
    private var codeSection: some View {
        if let otp = login.otpAuth, let code = OneTimeCode(otpAuthURL: otp) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                HStack {
                    Text(Self.spaced(code.code(at: context.date)))
                        .font(.system(size: 20, weight: .semibold, design: .monospaced))
                    Text("\(code.secondsRemaining(at: context.date))s").foregroundStyle(.secondary).monospacedDigit()
                    Spacer()
                    copyButton(code.code(at: context.date), concealed: true)
                }
            }
            Button("Remove Verification Codes", role: .destructive) { login.otpAuth = nil }
                .buttonStyle(.wispLink)
        } else {
            HStack {
                TextField("Setup key", text: $setupKey, prompt: Text("Setup key or otpauth:// link"))
                    .wispField()
                Button("Add") { addCode() }.disabled(setupKey.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Text(setupProblem ?? "When a site shows a QR code for an authenticator app, choose its \"can't scan\" option and paste the key here.")
                .font(.caption)
                .foregroundStyle(setupProblem == nil ? Color.secondary : Color.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func addCode() {
        let text = setupKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = text.lowercased().hasPrefix("otpauth://")
            ? OneTimeCode(otpAuthURL: text)
            : OneTimeCode(setupKey: text, issuer: login.host.isEmpty ? nil : login.host,
                          account: login.username.isEmpty ? nil : login.username)
        guard let code else {
            setupProblem = "That isn't a setup key \(Brand.name) understands."
            return
        }
        login.otpAuth = code.otpAuthURL
        setupKey = ""
        setupProblem = nil
    }

    private func copyButton(_ text: String, concealed: Bool) -> some View {
        Button {
            let board = NSPasteboard.general
            board.clearContents()
            board.setString(text, forType: .string)
            // Tells clipboard managers not to keep it (the nspasteboard.org convention).
            if concealed { board.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")) }
        } label: {
            Image(systemName: "doc.on.doc")
        }
        .buttonStyle(.wispText)
        .wispHelp("Copy")
        .disabled(text.isEmpty)
    }

    /// "https://www.Example.com/login" → "www.example.com".
    static func cleanHost(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let url = URL(string: trimmed.contains("://") ? trimmed : "https://" + trimmed), let host = url.host() {
            return host
        }
        return trimmed
    }

    /// "123456" → "123 456".
    static func spaced(_ code: String) -> String {
        guard code.count == 6 else { return code }
        return String(code.prefix(3)) + " " + String(code.suffix(3))
    }
}
