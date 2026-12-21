import AppKit
import BrowserCore
import Extensions
import Foundation
import Import
import Observation

/// What an import added, for the "Done" message.
struct ImportSummary: Equatable {
    var bookmarks = 0
    var pages = 0
    var tabs = 0
    var spaces = 0

    /// "Added 120 bookmarks, 4,800 pages of history and 12 tabs."
    var sentence: String {
        var parts: [String] = []
        func count(_ n: Int, _ one: String, _ many: String) -> String {
            "\(n.formatted()) \(n == 1 ? one : many)"
        }
        if bookmarks > 0 { parts.append(count(bookmarks, "bookmark", "bookmarks")) }
        if pages > 0 { parts.append(count(pages, "page of history", "pages of history")) }
        if tabs > 0 { parts.append(count(tabs, "tab", "tabs")) }
        if spaces > 0 { parts.append(count(spaces, "Space", "Spaces")) }
        guard let last = parts.popLast() else { return "Nothing new to add. You already have everything from there." }
        return "Added " + (parts.isEmpty ? last : parts.joined(separator: ", ") + " and " + last) + "."
    }
}

/// Bringing bookmarks, history, open tabs and extensions over from another browser. Shared by setup and
/// Settings ▸ Import. Reading happens off the main thread; nothing is changed in the other browser.
@MainActor
@Observable
final class BrowserImportModel {
    enum Phase: Equatable {
        case idle, reading, done(ImportSummary), failed(String)
    }

    enum ExtensionPhase {
        case idle
        case preparing(done: Int, total: Int)
        case confirming([ExtensionsService.PreparedInstall])
        case installing
        case done(Int)
    }

    private(set) var browsers: [DetectedBrowser] = []
    private(set) var isDetecting = false
    var selectedBrowserID: String? { didSet { syncSelection() } }
    var selectedProfileID: String?
    var kinds: Set<ImportKind> = [.bookmarks, .history, .tabs, .extensions]
    private(set) var phase: Phase = .idle
    /// Store extensions found in the other browser that aren't in Wisp yet.
    private(set) var foundExtensions: [ImportedExtension] = []
    var chosenExtensions: Set<String> = []
    private(set) var extensionPhase: ExtensionPhase = .idle
    /// Extensions that couldn't be added, with why.
    private(set) var extensionProblems: [String] = []

    @ObservationIgnored private let library: Library
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored private let extensions: ExtensionsService
    /// The window imported tabs go into (opens one if needed).
    @ObservationIgnored private let targetWindow: () -> BrowserWindowModel

    init(library: Library, settings: SettingsStore, extensions: ExtensionsService,
         targetWindow: @escaping () -> BrowserWindowModel) {
        self.library = library
        self.settings = settings
        self.extensions = extensions
        self.targetWindow = targetWindow
    }

    var selectedBrowser: DetectedBrowser? { browsers.first { $0.id == selectedBrowserID } }
    var selectedProfile: BrowserProfile? {
        selectedBrowser?.profiles.first { $0.id == selectedProfileID } ?? selectedBrowser?.profiles.first
    }
    /// The kinds the chosen browser offers and the user ticked.
    var effectiveKinds: Set<ImportKind> { kinds.intersection(selectedBrowser?.kinds ?? []) }
    var canImport: Bool {
        guard let browser = selectedBrowser, selectedProfile != nil, !effectiveKinds.isEmpty else { return false }
        return !browser.needsFullDiskAccess && phase != .reading
    }

    // MARK: Finding browsers

    /// Looks for installed browsers (again: after Full Disk Access is granted, say).
    func refresh() {
        guard !isDetecting else { return }
        isDetecting = true
        Task {
            let found = await Task.detached(priority: .userInitiated) { BrowserDetector.detect() }.value
            browsers = found
            isDetecting = false
            if selectedBrowserID == nil || !found.contains(where: { $0.id == selectedBrowserID }) {
                // Start on one that can be read now, not on a Full Disk Access request.
                selectedBrowserID = (found.first { !$0.needsFullDiskAccess } ?? found.first)?.id
            } else {
                syncSelection()
            }
        }
    }

    private func syncSelection() {
        guard let browser = selectedBrowser else { return }
        if !browser.profiles.contains(where: { $0.id == selectedProfileID }) { selectedProfileID = browser.profiles.first?.id }
        if case .done = phase { phase = .idle }
        if case .failed = phase { phase = .idle }
    }

    /// Opens System Settings at Full Disk Access, so Safari's bookmarks and history can be read.
    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: Importing

    func startImport() {
        guard canImport, let browser = selectedBrowser, let profile = selectedProfile else { return }
        let kinds = effectiveKinds
        phase = .reading
        Task {
            do {
                let data = try await BrowserImporter.read(browser, profile: profile, kinds: kinds)
                let summary = await apply(data, from: browser)
                foundExtensions = data.extensions.filter { !extensions.isInstalled($0.id) }
                chosenExtensions = Set(foundExtensions.filter(\.isEnabled).map(\.id))
                phase = .done(summary)
            } catch {
                phase = .failed(error.localizedDescription)
            }
        }
    }

    /// A bookmarks file exported from any browser (Safari: File ▸ Export ▸ Bookmarks).
    func importBookmarksFile(_ url: URL) {
        phase = .reading
        Task {
            let bookmarks = await Task.detached(priority: .userInitiated) { () -> [ImportedBookmark] in
                guard let data = try? Data(contentsOf: url) else { return [] }
                return BookmarksHTMLImporter.read(data)
            }.value
            guard !bookmarks.isEmpty else {
                phase = .failed("That file has no bookmarks \(Brand.name) can read. Choose a bookmarks file exported as HTML.")
                return
            }
            let summary = await apply(ImportedData(bookmarks: bookmarks), from: nil)
            phase = .done(summary)
        }
    }

    private func apply(_ data: ImportedData, from browser: DetectedBrowser?) async -> ImportSummary {
        var summary = ImportSummary()
        if let database = library.database {
            let bookmarks = data.bookmarks.map { (url: $0.url, title: $0.title, folder: $0.folder, isFavorite: $0.isFavorite) }
            summary.bookmarks = (try? await database.importBookmarks(bookmarks)) ?? 0
            let visits = data.history.map {
                (url: $0.url, title: $0.title, visits: $0.visitCount, typed: $0.typedCount, lastVisit: $0.lastVisit)
            }
            if (try? await database.importVisits(visits)) != nil { summary.pages = visits.count }
            await library.reloadBookmarks()
            await library.refreshRecent()
        }
        if !data.tabGroups.isEmpty { applyTabs(data.tabGroups, summary: &summary) }
        return summary
    }

    /// Arc's Spaces become Wisp Spaces (an existing Space with the same name is reused); other browsers'
    /// windows go into the Space you're in.
    private func applyTabs(_ groups: [ImportedTabGroup], summary: inout ImportSummary) {
        let window = targetWindow()
        for group in groups where !group.tabs.isEmpty {
            var spaceID = window.currentSpace?.id ?? settings.settings.spaces[0].id
            if let name = group.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty {
                if let existing = settings.settings.spaces.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    spaceID = existing.id
                } else {
                    let colors = SpaceColor.allCases
                    let space = settings.saveSpace(Space(name: name, icon: Space.iconChoices.first ?? "wisp.spark",
                                                         color: colors[settings.settings.spaces.count % colors.count]))
                    spaceID = space.id
                    summary.spaces += 1
                }
            }
            window.addImportedTabs(group.tabs, toSpace: spaceID)
            summary.tabs += group.tabs.count
        }
    }

    // MARK: Extensions

    /// Downloads and checks the extensions ticked in the import list, then asks once for all of them.
    func prepareChosenExtensions() {
        let chosen = foundExtensions.filter { chosenExtensions.contains($0.id) }
        prepareExtensions(chosen.map { (id: $0.id, name: $0.name) })
    }

    /// Downloads and checks store extensions (imported or recommended), then asks once for all of them.
    func prepareExtensions(_ items: [(id: String, name: String)]) {
        let items = items.filter { !extensions.isInstalled($0.id) }
        guard !items.isEmpty else { return }
        extensionProblems = []
        extensionPhase = .preparing(done: 0, total: items.count)
        Task {
            var prepared: [ExtensionsService.PreparedInstall] = []
            for (index, item) in items.enumerated() {
                do {
                    prepared.append(try await extensions.prepareWebStoreInstall(id: item.id))
                } catch {
                    extensionProblems.append("\(item.name): \(error.localizedDescription)")
                }
                extensionPhase = .preparing(done: index + 1, total: items.count)
            }
            extensionPhase = prepared.isEmpty ? .done(0) : .confirming(prepared)
        }
    }

    func isInstalled(_ id: String) -> Bool { extensions.isInstalled(id) }

    func confirmExtensions() {
        guard case .confirming(let prepared) = extensionPhase else { return }
        extensionPhase = .installing
        Task {
            for install in prepared { await extensions.finishInstall(install) }
            foundExtensions.removeAll { found in prepared.contains { $0.id == found.id } }
            extensionPhase = .done(prepared.count)
        }
    }

    func cancelExtensions() {
        if case .confirming(let prepared) = extensionPhase { prepared.forEach(extensions.discard) }
        extensionPhase = .idle
    }
}
