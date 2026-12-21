import BrowserCore
import Foundation

/// Unpacks an extension's ZIP archive into a folder with the system's `ditto`, then makes sure nothing in
/// it can point outside that folder (symbolic links are refused), and that it has a manifest.
public enum ExtensionArchive {
    public enum Failure: Error, Equatable {
        case unzipFailed
        case containsLinks
        case noManifest
    }

    /// Unpacks `archive` into `destination` (which must not exist yet). Runs off the main thread.
    public static func unpack(_ archive: Data, to destination: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let fileManager = FileManager.default
            let zip = fileManager.temporaryDirectory.appendingPathComponent("wisp-ext-\(UUID().uuidString).zip")
            try archive.write(to: zip)
            defer { try? fileManager.removeItem(at: zip) }
            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            do {
                try runDitto(["-x", "-k", zip.path, destination.path])
                try rejectLinks(in: destination)
                try check(try root(of: destination))
            } catch {
                try? fileManager.removeItem(at: destination)
                throw error
            }
        }.value
    }

    /// The folder holding `manifest.json`: the destination itself, or its only subfolder for archives that
    /// were zipped with their parent folder.
    public static func root(of folder: URL) throws -> URL {
        let fileManager = FileManager.default
        if fileManager.fileExists(atPath: folder.appendingPathComponent("manifest.json").path) { return folder }
        let children = (try? fileManager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let folders = children.filter { $0.hasDirectoryPath && !$0.lastPathComponent.hasPrefix("__MACOSX") }
        guard folders.count == 1,
              fileManager.fileExists(atPath: folders[0].appendingPathComponent("manifest.json").path) else {
            throw Failure.noManifest
        }
        return folders[0]
    }

    /// A folder is usable as an extension when it has a manifest and no symbolic links.
    public static func check(_ folder: URL) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: folder.appendingPathComponent("manifest.json").path) else {
            throw Failure.noManifest
        }
        try rejectLinks(in: folder)
    }

    /// Writes Wisp's compatibility shim into a store package, so its background starts even when it uses
    /// an event WebKit doesn't have (see `ExtensionCompatShim`). Does nothing when it's already there.
    /// Not used on a developer's own folder: Wisp doesn't change files it didn't unpack.
    public static func addCompatShim(to folder: URL) {
        guard let manifest = try? Data(contentsOf: folder.appendingPathComponent("manifest.json")) else { return }
        let edits = ExtensionCompatShim.edits(manifest: manifest) { path in
            try? String(contentsOf: folder.appendingPathComponent(path), encoding: .utf8)
        }
        func write(_ path: String) -> Bool {
            (try? edits[path]!.write(to: folder.appendingPathComponent(path), atomically: true, encoding: .utf8)) != nil
        }
        // The shim's own file first: a module background must never import it before it exists.
        if edits[ExtensionCompatShim.fileName] != nil, !write(ExtensionCompatShim.fileName) { return }
        for path in edits.keys where path != ExtensionCompatShim.fileName { _ = write(path) }
    }

    private static func rejectLinks(in folder: URL) throws {
        let fileManager = FileManager.default
        let keys: [URLResourceKey] = [.isSymbolicLinkKey]
        guard let walker = fileManager.enumerator(at: folder, includingPropertiesForKeys: keys) else { return }
        for case let url as URL in walker where (try? url.resourceValues(forKeys: Set(keys)))?.isSymbolicLink == true {
            throw Failure.containsLinks
        }
    }

    private static func runDitto(_ arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure.unzipFailed }
    }
}
