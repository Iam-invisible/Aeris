import AppKit
import BrowserCore
import Foundation

/// Makes, finds and removes web apps. A web app is a copy of Wisp's small runner app
/// (Contents/Helpers/WebAppRunner.app) in ~/Applications/Wisp Apps, with the site, name and icon written
/// into it and the copy signed again (changing Info.plist breaks the runner's signature, and an unsigned
/// app can't run on Apple silicon). Spotlight, Launchpad and the Dock treat it like any other app.
public enum WebAppInstaller {
    public enum Failure: Error, Equatable {
        case missingTemplate, couldNotCopy, couldNotSign
    }

    /// Keep the existing folder so installed web apps remain discoverable across renames.
    public static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Applications", isDirectory: true)
            .appendingPathComponent("Wisp Apps", isDirectory: true)
    }

    /// The runner inside Aeris.app (absent in `swift test`).
    public static var templateURL: URL? {
        let helpers = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/WebAppRunner.app")
        if FileManager.default.fileExists(atPath: helpers.path) { return helpers }
        return Bundle.main.url(forResource: "WebAppRunner", withExtension: "app")
    }

    /// Writes the app and returns where it is. Runs off the main thread.
    public static func install(_ app: WebApp, icon: CGImage?, template: URL? = templateURL) async throws -> URL {
        guard let template else { throw Failure.missingTemplate }
        let iconData = icon.flatMap(WebAppIcon.icnsData)
        return try await Task.detached(priority: .userInitiated) {
            try write(app, from: template, iconData: iconData)
        }.value
    }

    private static func write(_ app: WebApp, from template: URL, iconData: Data?) throws -> URL {
        let files = FileManager.default
        let folder = folder
        do {
            try files.createDirectory(at: folder, withIntermediateDirectories: true)
        } catch {
            throw Failure.couldNotCopy
        }
        let existing = Set(((try? files.contentsOfDirectory(atPath: folder.path)) ?? []).map { $0.lowercased() })
        let destination = folder.appendingPathComponent(WebAppNaming.fileName(for: app.name, existing: existing))
        let staging = try stage(app, from: template, iconData: iconData)
        guard sign(staging) else {
            try? files.removeItem(at: staging)
            throw Failure.couldNotSign
        }
        clearQuarantine(staging)
        do {
            try files.moveItem(at: staging, to: destination)
        } catch {
            try? files.removeItem(at: staging)
            throw Failure.couldNotCopy
        }
        return destination
    }

    /// Copies the runner to a temporary folder and makes it this app: its Info.plist and icon. Not signed yet.
    static func stage(_ app: WebApp, from template: URL, iconData: Data?) throws -> URL {
        let files = FileManager.default
        let staging = files.temporaryDirectory.appendingPathComponent("wisp-webapp-\(UUID().uuidString).app")
        do {
            try files.copyItem(at: template, to: staging)
            try writeInfo(app, in: staging, hasIcon: iconData != nil)
            if let iconData {
                // The runner has no resources of its own, so the folder may not exist yet.
                let resources = staging.appendingPathComponent("Contents/Resources", isDirectory: true)
                try files.createDirectory(at: resources, withIntermediateDirectories: true)
                try iconData.write(to: resources.appendingPathComponent("AppIcon.icns"))
            }
        } catch {
            try? files.removeItem(at: staging)
            throw Failure.couldNotCopy
        }
        return staging
    }

    private static func writeInfo(_ app: WebApp, in bundle: URL, hasIcon: Bool) throws {
        let url = bundle.appendingPathComponent("Contents/Info.plist")
        let data = try Data(contentsOf: url)
        guard var info = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else {
            throw Failure.couldNotCopy
        }
        info["CFBundleIdentifier"] = app.bundleIdentifier
        info["CFBundleName"] = String(app.name.prefix(15))
        info["CFBundleDisplayName"] = app.name
        info["WispWebAppURL"] = app.startURL.absoluteString
        info["WispWebAppID"] = app.id.uuidString
        info.removeValue(forKey: "CFBundleIconName")
        if hasIcon { info["CFBundleIconFile"] = "AppIcon" }
        let output = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try output.write(to: url, options: .atomic)
    }

    /// Wisp quarantines every file it writes (`LSFileQuarantineEnabled`, for downloads), so the copy of its
    /// own runner would be too, and Gatekeeper refuses an ad-hoc-signed app that's quarantined (or runs it
    /// from a read-only translocated copy). The app is made from Wisp's own bundle, not from the web.
    static func clearQuarantine(_ bundle: URL) {
        let items = FileManager.default.enumerator(at: bundle, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []
        for url in [bundle] + items {
            _ = url.withUnsafeFileSystemRepresentation { path in
                path.map { removexattr($0, "com.apple.quarantine", XATTR_NOFOLLOW) }
            }
        }
    }

    /// Ad-hoc signs the copy, like Wisp's own local builds.
    private static func sign(_ bundle: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--force", "--sign", "-", bundle.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// Where the app is now (the user may have moved it), or nil if it's gone.
    @MainActor
    public static func location(of app: WebApp) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.bundleIdentifier)
    }

    @MainActor
    public static func open(_ app: WebApp) {
        guard let url = location(of: app) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Quits the app if it's running, moves it to the Trash and deletes its sign-ins and website data.
    @MainActor
    public static func remove(_ app: WebApp) async {
        for running in NSRunningApplication.runningApplications(withBundleIdentifier: app.bundleIdentifier) {
            running.terminate()
        }
        if let url = location(of: app) {
            _ = try? await NSWorkspace.shared.recycle([url])
        }
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        let id = app.bundleIdentifier
        let leftovers = ["WebKit/\(id)", "Caches/\(id)", "HTTPStorages/\(id)", "HTTPStorages/\(id).binarycookies",
                         "Preferences/\(id).plist", "Saved Application State/\(id).savedState"]
        await Task.detached(priority: .utility) {
            for path in leftovers { try? FileManager.default.removeItem(at: library.appendingPathComponent(path)) }
        }.value
    }
}
