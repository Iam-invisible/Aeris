import AppKit
import BrowserCore
import Foundation
import Observation
import WebEngine
import WebKit

/// Wisp's built-in passwords: the saved logins (from the encrypted vault, read the first time they're
/// needed), autofill on pages, offering to save, strong passwords and verification codes. One for the app,
/// created by Shell only while the Passwords feature is on.
@MainActor
@Observable
public final class PasswordManager {
    public private(set) var logins: [SavedLogin] = []
    public private(set) var neverSaveSites: Set<String> = []
    public private(set) var isLoaded = false
    /// Why the vault couldn't be opened, for Settings.
    public private(set) var problem: String?

    /// Opens Settings ▸ Passwords (set by Shell).
    @ObservationIgnored public var openSettings: () -> Void = {}

    /// Shell knows when browser chrome has covered a field, even before AppKit moves focus.
    @ObservationIgnored public var allowsSuggestions: (WKWebView) -> Bool = { _ in true }
    @ObservationIgnored private weak var focusedPage: WKWebView?
    @ObservationIgnored private var focusRevision = 0

    private func endFocus(_ page: WKWebView?) {
        if page === focusedPage {
            focusedPage = nil
            focusRevision &+= 1
        }
        if let page { menu.hide(for: page) }
    }

    @ObservationIgnored private let vault: PasswordVault
    @ObservationIgnored private var loading: Task<Void, Never>?
    /// Writes run one at a time, in order, off the main thread; `flush()` waits for them (quitting).
    @ObservationIgnored private let writes = DispatchQueue(label: "wisp.passwords.vault", qos: .utility)
    @ObservationIgnored private let menu = AutofillMenu()
    @ObservationIgnored private let prompt = SavePasswordPrompt()
    /// A strong password Wisp suggested and saved for a page, so the form's later submit just completes it.
    @ObservationIgnored private var generated: [ObjectIdentifier: UUID] = [:]

    public init(vault: PasswordVault = .standard()) {
        self.vault = vault
        // The menu belongs to a focused field and the prompt to a visible page: neither may linger over another
        // tab, a Wisp page or a lock cover.
        WispWebView.addPageLeaveHandler { [weak self] leave in
            guard let self else { return }
            switch leave {
            case .lostFocus(let webView): endFocus(webView)
            case .windowCovered(let window):
                if focusedPage?.window === window { endFocus(focusedPage) }
                menu.hide(in: window)
                prompt.hide(in: window)
            }
        }
    }

    /// Hides any menu or prompt (the feature was turned off).
    public func close() {
        endFocus(focusedPage)
        menu.hide()
        prompt.hide()
    }

    // MARK: Vault

    /// Reads the vault once. Concurrent callers wait for the same read.
    public func load() async {
        if isLoaded { return }
        if let loading { return await loading.value }
        let vault = vault
        let task = Task {
            do {
                let contents = try await Task.detached(priority: .userInitiated) { try vault.load() }.value
                logins = contents.logins
                neverSaveSites = contents.neverSaveSites
                problem = nil
                isLoaded = true
            } catch VaultKey.Failure.denied {
                problem = "\(Brand.name) couldn't open its passwords because access to the Keychain was denied."
            } catch {
                problem = "\(Brand.name) couldn't open its saved passwords."
            }
        }
        loading = task
        await task.value
        loading = nil
    }

    private func persist() {
        let contents = VaultContents(logins: logins, neverSaveSites: neverSaveSites)
        let vault = vault
        writes.async { [weak self] in
            do {
                try vault.save(contents)
            } catch {
                Task { @MainActor in self?.problem = "\(Brand.name) couldn't save your passwords." }
            }
        }
    }

    /// Blocks until everything changed so far is on disk (quitting, tests).
    public func flush() { writes.sync {} }

    // MARK: Leaked password check

    /// Where the leaked-password check is. It only runs when asked (Settings ▸ Passwords) and its answer is kept in
    /// memory, never saved.
    public enum LeakCheckState: Equatable, Sendable {
        case notChecked, checking, checked(Date), failed
    }

    public private(set) var leakCheck: LeakCheckState = .notChecked
    /// SHA-1 hashes of the passwords the last check looked up, and the leaked ones among them with their count.
    /// Keyed by hash, so a password changed since then counts as not checked rather than as safe.
    private var checkedHashes: Set<String> = []
    private var leakedHashes: [String: Int] = [:]
    /// The lookup, swapped in tests so they never reach the network.
    @ObservationIgnored public var leakFetch: PasswordLeakCheck.Fetch = PasswordLeakCheck.live

    /// How many times this login's password was seen in data breaches, if the last check found it there.
    public func timesLeaked(_ login: SavedLogin) -> Int? {
        timesLeaked(password: login.password)
    }

    /// The same for any password (the login editor, as you type).
    public func timesLeaked(password: String) -> Int? {
        guard !leakedHashes.isEmpty, !password.isEmpty else { return nil }
        return leakedHashes[PasswordLeakCheck.hash(password)]
    }

    /// Logins whose password the last check didn't look up (added or changed since). Zero before any check.
    public var loginsChangedSinceLeakCheck: Int {
        guard case .checked = leakCheck else { return 0 }
        return logins.filter { !$0.password.isEmpty && !checkedHashes.contains(PasswordLeakCheck.hash($0.password)) }.count
    }

    /// Looks every saved password up in Have I Been Pwned's list (`PasswordLeakCheck`).
    public func checkForLeaks() async {
        await load()
        guard isLoaded, leakCheck != .checking else { return }
        leakCheck = .checking
        let hashes = Set(logins.filter { !$0.password.isEmpty }.map { PasswordLeakCheck.hash($0.password) })
        do {
            leakedHashes = try await PasswordLeakCheck.leaked(hashes, fetch: leakFetch)
            checkedHashes = hashes
            leakCheck = .checked(.now)
        } catch {
            leakCheck = .failed
        }
    }

    // MARK: Editing

    /// Adds a login, or replaces the one with the same id.
    public func save(_ login: SavedLogin) async {
        await load()
        guard isLoaded else { return }
        var login = login
        login.host = login.host.lowercased()
        if let index = logins.firstIndex(where: { $0.id == login.id }) {
            login.modified = Date()
            logins[index] = login
        } else {
            logins.append(login)
        }
        persist()
    }

    public func delete(_ ids: Set<UUID>) async {
        await load()
        guard isLoaded else { return }
        logins.removeAll { ids.contains($0.id) }
        persist()
    }

    public func removeNeverSave(_ site: String) async {
        await load()
        guard isLoaded, neverSaveSites.remove(site) != nil else { return }
        persist()
    }

    public struct ImportSummary: Equatable, Sendable {
        public var added = 0
        public var updated = 0
        public var unchanged = 0
        public var skipped = 0
        public var format = ""
    }

    /// Merges a CSV export from another browser or password manager. A login for the same host and username
    /// gets the file's password; everything else is added.
    public func importCSV(_ text: String) async throws -> ImportSummary {
        let result = try PasswordCSV.parse(text)
        await load()
        guard isLoaded else { throw PasswordVault.Failure.unreadable }
        var summary = ImportSummary(skipped: result.skipped, format: result.format)
        for imported in result.logins {
            if let index = logins.firstIndex(where: { $0.host == imported.host && $0.username == imported.username }) {
                if logins[index].password == imported.password, logins[index].otpAuth != nil || imported.otpAuth == nil {
                    summary.unchanged += 1
                } else {
                    logins[index].password = imported.password
                    if imported.otpAuth != nil { logins[index].otpAuth = imported.otpAuth }
                    if logins[index].notes.isEmpty { logins[index].notes = imported.notes }
                    logins[index].modified = Date()
                    summary.updated += 1
                }
            } else {
                logins.append(imported)
                summary.added += 1
            }
        }
        if summary.added + summary.updated > 0 { persist() }
        return summary
    }

    /// All logins as CSV (Safari's format, which most apps import). The caller confirms the owner first.
    public func exportCSV() -> String { PasswordCSV.export(logins) }

    // MARK: Autofill

    /// Handles a message from a page. Returns whether the suggestions menu is showing.
    public func handle(_ event: AutofillEvent, in webView: WKWebView, url: URL) -> Bool {
        switch event {
        case .focus(let field, let rect, let typed):
            guard LoginSite.canFill(url), allowsSuggestions(webView) else { endFocus(webView); return false }
            if focusedPage !== webView { endFocus(focusedPage) }
            focusedPage = webView
            focusRevision &+= 1
            let revision = focusRevision
            prompt.hide(for: webView)
            if !isLoaded {
                // First sign-in field since launch: read the vault, then offer what's there.
                // The reply says the menu is open so keys reach it once it shows; if there's nothing to
                // offer, the page is told it closed.
                Task {
                    await load()
                    guard focusRevision == revision else {
                        if focusedPage !== webView { PasswordAutofillScript.menuClosed(in: webView) }
                        return
                    }
                    if !showMenu(field: field, rect: rect, typed: typed, webView: webView, url: url) {
                        PasswordAutofillScript.menuClosed(in: webView)
                    }
                }
                return true
            }
            return showMenu(field: field, rect: rect, typed: typed, webView: webView, url: url)
        case .blur:
            endFocus(webView)
            return false
        case .key(let key):
            guard focusedPage === webView, allowsSuggestions(webView) else { endFocus(webView); return false }
            menu.handle(key)
            return menu.isShowing
        case .submit(let username, let password, let isNew):
            endFocus(webView)
            // Private windows fill but never save.
            guard webView.configuration.websiteDataStore.isPersistent else { return false }
            Task { await offerToSave(username: username, password: password, isNew: isNew, webView: webView, url: url) }
            return false
        }
    }

    private func showMenu(field: AutofillEvent.Field, rect: CGRect, typed: String, webView: WKWebView, url: URL) -> Bool {
        guard focusedPage === webView, allowsSuggestions(webView), stillOn(url, webView) else {
            endFocus(webView)
            return false
        }
        let matching = LoginSite.logins(logins, for: url)
        var choices: [AutofillChoice] = []
        switch field {
        case .username, .password:
            // In the username field the list narrows as you type (and closes when nothing fits). In the
            // password field, what's in the username field picks the login when it fits one, else all show.
            let fitting = LoginSite.logins(matching, matching: typed)
            let filtered = field == .username || !fitting.isEmpty ? fitting : matching
            choices = filtered.prefix(6).map {
                AutofillChoice(title: $0.username.isEmpty ? "No username" : $0.username, subtitle: $0.host,
                               systemImage: "key.fill", action: .login($0.id))
            }
        case .newPassword:
            let strong = PasswordGenerator.strong()
            choices = [AutofillChoice(title: "Use strong password", subtitle: strong, systemImage: "key.viewfinder",
                                      action: .strongPassword(strong))]
        case .code:
            choices = matching.filter { $0.otpAuth != nil }.prefix(4).map {
                AutofillChoice(title: "Verification code", subtitle: $0.username.isEmpty ? $0.host : $0.username,
                               systemImage: "lock.rotation", action: .code($0.id))
            }
        case .newUsername:
            choices = []
        }
        guard !choices.isEmpty else { menu.hide(); return false }
        if field != .newPassword {
            choices.append(AutofillChoice(title: "Passwords…", systemImage: "list.bullet", action: .openPasswords))
        }
        menu.show(choices, under: rect, in: webView) { [weak self, weak webView] choice in
            guard let self, let webView else { return }
            Task { await self.perform(choice.action, in: webView, url: url) }
        }
        return true
    }

    private func perform(_ action: AutofillChoice.Action, in webView: WKWebView, url: URL) async {
        guard allowsSuggestions(webView), stillOn(url, webView) else { return }
        switch action {
        case .login(let id):
            guard let login = logins.first(where: { $0.id == id }) else { return }
            guard await OwnerCheck.confirm("fill your password for \(login.host)"),
                  allowsSuggestions(webView), stillOn(url, webView) else { return }
            if await PasswordAutofillScript.fill(username: login.username, password: login.password, in: webView) {
                markUsed(id)
            }
        case .strongPassword(let password):
            guard await PasswordAutofillScript.fillNewPassword(password, in: webView),
                  let host = LoginSite.host(of: url) else { return }
            // Saved right away, as Safari does, so the new password can't be lost if the page doesn't say
            // it was sent. The form's submit fills in the username.
            let login = SavedLogin(host: host, username: "", password: password)
            generated[ObjectIdentifier(webView)] = login.id
            await save(login)
        case .code(let id):
            guard let login = logins.first(where: { $0.id == id }), let otp = login.otpAuth,
                  let code = OneTimeCode(otpAuthURL: otp) else { return }
            guard await OwnerCheck.confirm("fill a verification code for \(login.host)"),
                  allowsSuggestions(webView), stillOn(url, webView) else { return }
            _ = await PasswordAutofillScript.fillCode(code.code(at: Date()), in: webView)
        case .openPasswords:
            openSettings()
        }
    }

    /// The page is still on the site the choice was made for (it may have navigated during Touch ID).
    private func stillOn(_ url: URL, _ webView: WKWebView) -> Bool {
        guard let current = webView.url else { return false }
        return LoginSite.host(of: current) == LoginSite.host(of: url) && LoginSite.canFill(current)
    }

    private func markUsed(_ id: UUID) {
        guard let index = logins.firstIndex(where: { $0.id == id }) else { return }
        logins[index].lastUsed = Date()
        persist()
    }

    private func offerToSave(username: String, password: String, isNew: Bool, webView: WKWebView, url: URL) async {
        guard let host = LoginSite.host(of: url), LoginSite.canFill(url) else { return }
        await load()
        guard isLoaded else { return }
        let site = LoginSite.site(forHost: host)
        // A strong password Wisp just saved for this page: add the username and stop there.
        if let id = generated.removeValue(forKey: ObjectIdentifier(webView)),
           let index = logins.firstIndex(where: { $0.id == id }), logins[index].password == password {
            if logins[index].username.isEmpty, !username.isEmpty {
                logins[index].username = username
                persist()
            }
            return
        }
        let sameSite = logins.filter { LoginSite.site(forHost: $0.host) == site }
        if let known = sameSite.first(where: { $0.username == username && $0.password == password }) {
            markUsed(known.id)
            return
        }
        let existing = sameSite.first { $0.username == username }
        if existing == nil, neverSaveSites.contains(site) { return }
        prompt.show(site: site, username: username, isUpdate: existing != nil, in: webView) { [weak self] answer in
            guard let self else { return }
            Task {
                switch answer {
                case .save:
                    if var login = existing {
                        login.password = password
                        login.lastUsed = Date()
                        await self.save(login)
                    } else {
                        await self.save(SavedLogin(host: host, username: username, password: password, lastUsed: Date()))
                    }
                case .never:
                    self.neverSaveSites.insert(site)
                    self.persist()
                case .notNow:
                    break
                }
            }
        }
    }

    /// The web view is going away or leaving its window: drop anything shown for it.
    public func webViewWillGoAway(_ webView: WKWebView) {
        menu.hide()
        prompt.hide(for: webView)
        generated.removeValue(forKey: ObjectIdentifier(webView))
    }
}
