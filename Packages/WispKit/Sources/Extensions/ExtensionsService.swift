import AppKit
import BrowserCore
import Foundation
import Observation
import WebKit

/// Installs, loads and updates extensions, and remembers what each one is allowed to do.
///
/// It's created at launch, but only reads a tiny JSON file there. WebKit's extension controller (and each
/// extension's background page) only exist once an extension is installed and on, so Wisp without
/// extensions pays nothing. There's one controller for the whole app: every profile's web views share it,
/// so each extension runs once, not once per Space (see DECISIONS.md).
@MainActor
@Observable
public final class ExtensionsService {
    public private(set) var registry: ExtensionRegistry
    /// Loaded extensions by record id.
    public private(set) var contexts: [String: WKWebExtensionContext] = [:]
    /// Why an extension couldn't load or update, by record id (shown in Settings).
    public private(set) var problems: [String: String] = [:]
    /// Bumped when an extension's button changes (icon, badge, title), so toolbar views redraw.
    public private(set) var actionRevision = 0
    /// Nil until an extension is on.
    @ObservationIgnored public private(set) var controller: WKWebExtensionController?
    /// Called once, when the controller is created: the app sets its delegate and hands it to web views.
    @ObservationIgnored public var onControllerCreated: ((WKWebExtensionController) -> Void)?

    @ObservationIgnored private let root: URL
    /// False in tests: extension storage then lives in memory only.
    @ObservationIgnored private let persistent: Bool
    /// Added to the user agent of extensions' own pages (background, popups, options), like tabs have.
    @ObservationIgnored private let applicationNameForUserAgent: String?
    @ObservationIgnored private let file: ExtensionRegistryFile
    @ObservationIgnored private let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral // no cookies sent to or kept from Google
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }()
    @ObservationIgnored private var updateTask: Task<Void, Never>?
    static let maxPackageSize = 200 * 1024 * 1024

    /// - Parameters:
    ///   - root: the folder for packages and `extensions.json`.
    ///   - applicationNameForUserAgent: the browser's user-agent suffix ("Version/… Safari/…"). Without it,
    ///     extensions that check which browser they're in find neither Safari nor Chrome.
    public init(root: URL, persistent: Bool = true, applicationNameForUserAgent: String? = nil) {
        self.root = root
        self.persistent = persistent
        self.applicationNameForUserAgent = applicationNameForUserAgent
        file = ExtensionRegistryFile(url: root.appendingPathComponent("extensions.json"))
        registry = file.exists ? file.load() : ExtensionRegistry()
    }

    public var records: [ExtensionRecord] { registry.records }
    public var hasEnabledExtensions: Bool { registry.records.contains(where: \.isEnabled) }

    /// At launch: creates the controller and loads every extension that's on (does nothing without any).
    /// Call it before the first web view is made, so every page gets the extensions' content scripts.
    public func start() {
        guard hasEnabledExtensions else { return }
        _ = ensureController()
        Task {
            for record in registry.records where record.isEnabled { await load(record) }
            scheduleUpdateChecks()
        }
    }

    // MARK: Controller

    @discardableResult
    func ensureController() -> WKWebExtensionController {
        if let controller { return controller }
        let configuration: WKWebExtensionController.Configuration = persistent ? .default() : .nonPersistent()
        configuration.defaultWebsiteDataStore = persistent ? .default() : .nonPersistent()
        if let applicationNameForUserAgent {
            let webViewConfiguration = configuration.webViewConfiguration ?? WKWebViewConfiguration() // a copy
            webViewConfiguration.applicationNameForUserAgent = applicationNameForUserAgent
            configuration.webViewConfiguration = webViewConfiguration
        }
        let controller = WKWebExtensionController(configuration: configuration)
        self.controller = controller
        onControllerCreated?(controller)
        return controller
    }

    private func load(_ record: ExtensionRecord) async {
        do {
            let folder = try folder(for: record)
            if record.isFromWebStore { ExtensionArchive.addCompatShim(to: folder) }
            let webExtension = try await WKWebExtension(resourceBaseURL: folder)
            let context = WKWebExtensionContext(for: webExtension)
            context.uniqueIdentifier = record.id
            if let base = URL(string: "webkit-extension://\(record.id.lowercased())/") { context.baseURL = base }
            context.isInspectable = true
            context.inspectionName = record.name
            context.hasAccessToPrivateData = record.allowsPrivateWindows
            apply(record, to: context)
            try ensureController().load(context)
            contexts[record.id] = context
            problems[record.id] = nil
            actionRevision += 1
        } catch {
            problems[record.id] = "Couldn't load: \(error.localizedDescription)"
        }
    }

    private func unload(_ id: String) {
        guard let context = contexts.removeValue(forKey: id) else { return }
        try? controller?.unload(context)
        actionRevision += 1
    }

    /// Restores what the user allowed and denied.
    private func apply(_ record: ExtensionRecord, to context: WKWebExtensionContext) {
        for name in record.grantedPermissions {
            context.setPermissionStatus(.grantedExplicitly, for: WKWebExtension.Permission(rawValue: name))
        }
        for name in record.deniedPermissions {
            context.setPermissionStatus(.deniedExplicitly, for: WKWebExtension.Permission(rawValue: name))
        }
        for pattern in record.grantedSites {
            if let match = try? WKWebExtension.MatchPattern(string: pattern) {
                context.setPermissionStatus(.grantedExplicitly, for: match)
            }
        }
        for pattern in record.deniedSites {
            if let match = try? WKWebExtension.MatchPattern(string: pattern) {
                context.setPermissionStatus(.deniedExplicitly, for: match)
            }
        }
    }

    /// Saves a context's current permissions (after the user answered a prompt).
    public func savePermissions(of context: WKWebExtensionContext) {
        guard let id = id(of: context) else { return }
        registry.update(id) { record in
            record.grantedPermissions = context.grantedPermissions.keys.map(\.rawValue).sorted()
            record.deniedPermissions = context.deniedPermissions.keys.map(\.rawValue).sorted()
            record.grantedSites = context.grantedPermissionMatchPatterns.keys.map { $0.string }.sorted()
            record.deniedSites = context.deniedPermissionMatchPatterns.keys.map { $0.string }.sorted()
        }
        save()
    }

    public func id(of context: WKWebExtensionContext) -> String? {
        contexts.first { $0.value === context }?.key
    }

    public func record(for context: WKWebExtensionContext) -> ExtensionRecord? {
        id(of: context).flatMap(registry.record)
    }

    /// An extension's button changed (icon, badge, title).
    public func noteActionChanged() { actionRevision += 1 }

    // MARK: Installing

    /// An extension that's downloaded, checked and unpacked, waiting for the user to allow it.
    @MainActor
    public struct PreparedInstall {
        public let id: String
        public let webExtension: WKWebExtension
        public let source: ExtensionRecord.Source
        /// Where it was unpacked (store packages), or the folder itself (unpacked extensions).
        let folder: URL
        let staging: URL?

        public var name: String { webExtension.displayName ?? webExtension.displayShortName ?? "Extension" }
        public var version: String { webExtension.version ?? webExtension.displayVersion ?? "1.0" }
        /// What the user is asked to allow, in plain words.
        public var permissionLines: [String] {
            ExtensionPermissionSummary.lines(
                permissions: Set(webExtension.requestedPermissions.map(\.rawValue)),
                sitePatterns: Set(webExtension.allRequestedMatchPatterns.map { $0.string }))
        }
        public func icon(size: CGFloat) -> NSImage? { webExtension.icon(for: CGSize(width: size, height: size)) }
    }

    public enum InstallError: LocalizedError {
        case download(String)
        case tooLarge
        case unsupported(String)

        public var errorDescription: String? {
            switch self {
            case .download(let reason): "The Chrome Web Store didn't send the extension (\(reason))."
            case .tooLarge: "The extension is too large."
            case .unsupported(let reason): reason
            }
        }
    }

    /// Downloads an extension from the Chrome Web Store, checks its signature and unpacks it.
    public func prepareWebStoreInstall(id: String) async throws -> PreparedInstall {
        let data = try await download(ChromeWebStore.downloadURL(id: id))
        let package = try CRXPackage(data: data, expectedID: id)
        return try await prepare(package: package, id: id)
    }

    private func prepare(package: CRXPackage, id: String) async throws -> PreparedInstall {
        let staging = root.appendingPathComponent(".staging").appendingPathComponent(UUID().uuidString)
        do {
            try await ExtensionArchive.unpack(package.archive, to: staging)
            let folder = try ExtensionArchive.root(of: staging)
            let webExtension = try await WKWebExtension(resourceBaseURL: folder)
            try Self.checkSupported(webExtension)
            return PreparedInstall(id: id, webExtension: webExtension, source: .webStore, folder: folder, staging: staging)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            throw error
        }
    }

    /// An unpacked extension folder (for developers). It's loaded from where it is, not copied.
    public func prepareFolderInstall(_ folder: URL) async throws -> PreparedInstall {
        try ExtensionArchive.check(folder)
        let webExtension = try await WKWebExtension(resourceBaseURL: folder)
        try Self.checkSupported(webExtension)
        let existing = registry.records.first { $0.source == .folder(folder) }
        let id = existing?.id ?? "folder-\(UUID().uuidString.lowercased())"
        return PreparedInstall(id: id, webExtension: webExtension, source: .folder(folder), folder: folder, staging: nil)
    }

    private static func checkSupported(_ webExtension: WKWebExtension) throws {
        guard webExtension.supportsManifestVersion(webExtension.manifestVersion), webExtension.manifestVersion >= 2 else {
            throw InstallError.unsupported("This extension uses a manifest version \(Brand.name) can't run.")
        }
    }

    /// Installs a prepared extension (or a new version of one) and turns it on with what it asked for.
    public func finishInstall(_ prepared: PreparedInstall) async {
        var record = ExtensionRecord(id: prepared.id, name: prepared.name, version: prepared.version, source: prepared.source)
        record.grantedPermissions = prepared.webExtension.requestedPermissions.map(\.rawValue).sorted()
        record.grantedSites = prepared.webExtension.allRequestedMatchPatterns.map { $0.string }.sorted()
        if prepared.staging != nil {
            let destination = packageFolder(id: prepared.id, version: prepared.version)
            try? FileManager.default.removeItem(at: destination)
            do {
                try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: prepared.folder, to: destination)
            } catch {
                problems[prepared.id] = "Couldn't install: \(error.localizedDescription)"
                discard(prepared)
                return
            }
            discard(prepared)
        }
        let wasLoaded = contexts[prepared.id] != nil
        unload(prepared.id)
        registry.upsert(record)
        save()
        if registry.record(prepared.id)?.isEnabled == true || !wasLoaded {
            registry.update(prepared.id) { $0.isEnabled = true }
            await load(registry.record(prepared.id)!)
        }
        removeOldVersions(of: prepared.id)
        save()
        scheduleUpdateChecks()
    }

    /// Throws away a prepared install the user didn't allow.
    public func discard(_ prepared: PreparedInstall) {
        if let staging = prepared.staging { try? FileManager.default.removeItem(at: staging) }
    }

    public func isInstalled(_ id: String) -> Bool { registry.record(id) != nil }

    // MARK: Managing

    public func setEnabled(_ id: String, _ enabled: Bool) async {
        guard let record = registry.record(id), record.isEnabled != enabled else { return }
        registry.update(id) { $0.isEnabled = enabled }
        save()
        if enabled { await load(registry.record(id)!) } else { unload(id) }
    }

    public func setAllowsPrivateWindows(_ id: String, _ allowed: Bool) {
        registry.update(id) { $0.allowsPrivateWindows = allowed }
        contexts[id]?.hasAccessToPrivateData = allowed
        save()
    }

    public func setPinned(_ id: String, _ pinned: Bool) {
        registry.update(id) { $0.isPinned = pinned }
        save()
    }

    /// Reloads an unpacked extension after its files changed.
    public func reload(_ id: String) async {
        guard let record = registry.record(id), record.isEnabled else { return }
        unload(id)
        await load(record)
    }

    /// Uninstalls: unloads it, deletes its stored data and (for store extensions) its files.
    public func remove(_ id: String) async {
        if let context = contexts[id], let controller {
            let types = WKWebExtensionController.allExtensionDataTypes
            if let record = await controller.dataRecord(ofTypes: types, for: context) {
                await withCheckedContinuation { continuation in
                    controller.removeData(ofTypes: types, from: [record]) { continuation.resume() }
                }
            }
        }
        unload(id)
        if registry.record(id)?.isFromWebStore == true {
            try? FileManager.default.removeItem(at: root.appendingPathComponent(id))
        }
        registry.remove(id)
        problems[id] = nil
        save()
    }

    // MARK: Updates

    /// Checks the Chrome Web Store once a day while Wisp runs (only when store extensions are installed).
    private func scheduleUpdateChecks() {
        guard updateTask == nil, registry.records.contains(where: \.isFromWebStore) else { return }
        updateTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(60)) // stay out of the way of launch
            while !Task.isCancelled {
                await self?.checkForUpdates()
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }

    /// Installs newer versions of store extensions. A version that asks for more than the user allowed
    /// isn't installed; Settings says so, and reinstalling from the store asks again.
    public func checkForUpdates(force: Bool = false) async {
        guard force || registry.needsUpdateCheck(now: .now) else { return }
        let installed = registry.records.filter(\.isFromWebStore).map { (id: $0.id, version: $0.version) }
        guard !installed.isEmpty, let reply = try? await download(ChromeWebStore.updateCheckURL(installed)) else { return }
        registry.lastUpdateCheck = .now
        save()
        for update in ExtensionUpdateResponse.updates(from: reply) {
            guard let record = registry.record(update.id),
                  ExtensionVersion.isNewer(update.version, than: record.version) else { continue }
            do {
                let package = try CRXPackage(data: try await download(update.packageURL), expectedID: update.id)
                let prepared = try await prepare(package: package, id: update.id)
                let wanted = Set(prepared.webExtension.requestedPermissions.map(\.rawValue))
                let wantedSites = Set(prepared.webExtension.allRequestedMatchPatterns.map { $0.string })
                guard wanted.isSubset(of: record.grantedPermissions), wantedSites.isSubset(of: record.grantedSites) else {
                    discard(prepared)
                    problems[update.id] = "Version \(update.version) asks for more access. Reinstall it from the Chrome Web Store to update."
                    continue
                }
                await finishInstall(prepared)
            } catch {
                problems[update.id] = "Couldn't update: \(error.localizedDescription)"
            }
        }
    }

    // MARK: Files

    private func packageFolder(id: String, version: String) -> URL {
        root.appendingPathComponent(id).appendingPathComponent(version)
    }

    private func folder(for record: ExtensionRecord) throws -> URL {
        switch record.source {
        case .folder(let url): return url
        case .webStore: return packageFolder(id: record.id, version: record.version)
        }
    }

    private func removeOldVersions(of id: String) {
        guard let record = registry.record(id), record.isFromWebStore else { return }
        let folder = root.appendingPathComponent(id)
        let versions = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        for version in versions where version != record.version {
            try? FileManager.default.removeItem(at: folder.appendingPathComponent(version))
        }
    }

    private func download(_ url: URL) async throws -> Data {
        let (data, response) = try await session.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            throw InstallError.download("status \(status)")
        }
        guard data.count <= Self.maxPackageSize else { throw InstallError.tooLarge }
        guard !data.isEmpty else { throw InstallError.download("empty reply") }
        return data
    }

    private func save() {
        try? file.save(registry)
    }
}
