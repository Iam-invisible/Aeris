import AppKit
import BrowserCore
import WebKit

/// Only bytes pinned by the installed app reach this bridge. Library validation remains enabled.
/// dlclose is unsafe for Swift metadata. Unlink the loading copy immediately and retain a handle
/// until process exit. Removing a package still removes its file and all entry points in the UI.
@MainActor
enum NativeTool {
    private static var handles: [String: UnsafeMutableRawPointer] = [:]

    static func symbol(_ item: StoreListing, data: Data, name: String) throws -> UnsafeMutableRawPointer {
        try ModFiles.verify(data, item)
        if handles[item.sha256] == nil {
            let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false,
                                                    attributes: [.posixPermissions: 0o700])
            defer { try? FileManager.default.removeItem(at: folder) }
            let url = folder.appending(path: item.filename)
            try data.write(to: url, options: .withoutOverwriting)
            handles[item.sha256] = dlopen(url.path, RTLD_NOW | RTLD_LOCAL | RTLD_FIRST)
        }
        guard let handle = handles[item.sha256], let symbol = dlsym(handle, name) else { throw ModFeed.Failure.invalid }
        return symbol
    }

    static func panel(_ item: StoreListing, data: Data, page: WKWebView?, directory: URL, question: String = "") throws -> NSViewController {
        guard item.kind == .native else { throw ModFeed.Failure.invalid }
        let pointer = try symbol(item, data: data, name: "WispMakeToolV1")
        // Exact C signature of Mods/Entry.swift. The host consumes its retained controller once.
        typealias Factory = @convention(c) (WKWebView?, NSURL, NSString) -> UnsafeMutableRawPointer
        let result = unsafeBitCast(pointer, to: Factory.self)(page, directory as NSURL, question as NSString)
        return Unmanaged<NSViewController>.fromOpaque(result).takeRetainedValue()
    }
}
