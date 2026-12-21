import Foundation

/// The browser’s display name is independent of the existing profile on disk.
public enum Brand {
    public static let name = "Aeris"

    // Keep the original profile for library data, mods and the encrypted vault.
    static let profileDirectory = "Wisp"

    /// The shared application support directory, created on first use.
    public static var applicationSupportURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent(profileDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
