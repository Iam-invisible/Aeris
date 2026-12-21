import Foundation
import Security

/// The DMG ships two signed forms of one build. Once the flight is over, install
/// the pre-signed movie-free form as a unit, preserving a valid app on disk.
enum FirstRunApp {
    static func finishSetup() {
        let app = Bundle.main.bundleURL
        let archive = app.appending(path: "Contents/Resources/AfterSetup.zip")
        let files = FileManager.default
        guard files.fileExists(atPath: archive.path),
              Bundle.main.bundleIdentifier == "com.wisp.browser",
              files.isWritableFile(atPath: app.path),
              files.isWritableFile(atPath: app.deletingLastPathComponent().path),
              let original = identity(app),
              let current = verifiedCode(app),
              isRunningCopy(current) else { return }

        // The replacement directory is private and on the installation volume.
        // Read-only installs and failed replacements can retry on the next launch.
        do {
            let work = try files.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                     appropriateFor: app, create: true)
            defer { try? files.removeItem(at: work) }
            let slim = work.appending(path: "Aeris.app", directoryHint: .isDirectory)
            let unpack = Process()
            unpack.executableURL = URL(filePath: "/usr/bin/ditto")
            unpack.arguments = ["-x", "-k", archive.path, slim.path]
            try unpack.run()
            unpack.waitUntilExit()
            guard unpack.terminationStatus == 0, identity(slim) != nil,
                  !files.fileExists(atPath: slim.appending(path: "Contents/Resources/Meadow.mp4").path),
                  !files.fileExists(atPath: slim.appending(path: "Contents/Resources/AfterSetup.zip").path),
                  files.contentsEqual(atPath: app.appending(path: "Contents/Info.plist").path,
                                      andPath: slim.appending(path: "Contents/Info.plist").path),
                  let replacement = verifiedCode(slim), matchesSigner(current, replacement),
                  identity(app) == original else { return }
            _ = try files.replaceItemAt(app, withItemAt: slim)
        } catch {
            // Keep the working first-run build if the volume is full or access was denied.
            return
        }
    }

    // Read fresh metadata so an update installed during extraction wins.
    private static func identity(_ url: URL) -> UInt64? {
        guard let info = try? FileManager.default.attributesOfItem(atPath: url.path),
              info[.type] as? FileAttributeType == .typeDirectory else { return nil }
        return info[.systemFileNumber] as? UInt64
    }

    private static func verifiedCode(_ app: URL) -> SecStaticCode? {
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, nil) == errSecSuccess else { return nil }
        return code
    }

    private static func isRunningCopy(_ installed: SecStaticCode) -> Bool {
        var running: SecCode?
        var diskCode: SecStaticCode?
        guard SecCodeCopySelf([], &running) == errSecSuccess, let running,
              SecCodeCopyStaticCode(running, [], &diskCode) == errSecSuccess, let diskCode else { return false }
        return CFEqual(installed, diskCode)
    }

    private static func matchesSigner(_ current: SecStaticCode, _ replacement: SecStaticCode) -> Bool {
        var info: CFDictionary?
        guard SecCodeCopySigningInformation(current, [], &info) == errSecSuccess,
              let flags = (info as? [String: Any])?[kSecCodeInfoFlags as String] as? UInt32 else { return false }
        // Ad-hoc test builds have a different designated requirement for each seal.
        // The signed outer bundle already pins the exact archive.
        if flags & SecCodeSignatureFlags.adhoc.rawValue != 0 { return true }
        var requirement: SecRequirement?
        guard SecCodeCopyDesignatedRequirement(current, [], &requirement) == errSecSuccess,
              let requirement else { return false }
        return SecStaticCodeCheckValidity(replacement, [], requirement) == errSecSuccess
    }
}
