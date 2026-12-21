import Foundation

/// Finds the browsers on this Mac that Wisp can import from, so the import screen only offers real choices.
/// Only looks at folders (cheap `stat`s and small JSON/INI/plist files); nothing heavy is opened.
public enum BrowserDetector {
    /// Installed browsers with at least one profile that has data, in the import screen's order.
    /// `home` is injectable for tests.
    ///
    /// Safari is listed whenever `~/Library/Safari` exists, with `needsFullDiskAccess` set when macOS blocks
    /// reading it. A Chromium-family folder macOS won't let Wisp list is reported the same way, with a guessed
    /// "Default" profile, so the UI can ask for Full Disk Access instead of hiding the browser.
    public static func detect(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [DetectedBrowser] {
        KnownBrowser.all.compactMap { detect($0, home: home) }
    }

    static func detect(_ browser: KnownBrowser, home: URL) -> DetectedBrowser? {
        let fm = FileManager.default
        let root = browser.dataFolder(home: home)
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }

        func make(_ profiles: [BrowserProfile], blocked: Bool = false) -> DetectedBrowser? {
            guard !profiles.isEmpty else { return nil }
            return DetectedBrowser(id: browser.id, name: browser.name, bundleIdentifier: browser.bundleIdentifier,
                                   family: browser.family, profiles: profiles, kinds: browser.kinds,
                                   needsFullDiskAccess: blocked)
        }

        switch browser.family {
        case .safari:
            return make([BrowserProfile(name: "Default", folder: root)], blocked: !FullDiskAccess.isGranted(home: home))
        case .chromium, .arc:
            if isBlocked(root) {
                return make([BrowserProfile(name: "Default", folder: root.appendingPathComponent("Default"))], blocked: true)
            }
            return make(ChromiumProfiles.find(in: root))
        case .firefox:
            return make(FirefoxProfiles.find(in: root))
        case .orion:
            return make(OrionReader.profiles(in: root))
        }
    }

    /// True when the folder exists but listing it fails with a permission error.
    private static func isBlocked(_ folder: URL) -> Bool {
        do {
            _ = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            return false
        } catch {
            return ImportError.isPermissionDenied(error)
        }
    }
}
