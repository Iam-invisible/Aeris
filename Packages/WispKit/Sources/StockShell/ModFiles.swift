import BrowserCore
import CryptoKit
import Foundation

/// Content pins come from the signed app. Neither a server response nor a saved preference can authorize new code.
struct ModFeed: Decodable, Sendable {
    let source: URL?
    let items: [StoreListing]

    static func load(_ data: Data) throws -> Self {
        let feed = try JSONDecoder().decode(Self.self, from: data)
        guard feed.items.allSatisfy(\.valid),
              Set(feed.items.map { $0.id.lowercased() }).count == feed.items.count else { throw Failure.invalid }
        return feed
    }

    enum Failure: LocalizedError {
        case invalid, offline, failed, unsafe
        var errorDescription: String? {
            switch self {
            case .invalid: "This download doesn’t match \(Brand.name)’s catalog. Try again."
            case .offline: "This build has no mod download server."
            case .failed: "\(Brand.name) couldn’t download this mod. Try again later."
            case .unsafe: "\(Brand.name) couldn’t safely access the Mods folder."
            }
        }
    }
}

/// One regular file per mod. No archive extraction, download cache, or installation receipts.
actor ModFiles {
    let root: URL
    let feed: ModFeed
    typealias Failure = ModFeed.Failure
    private let files = FileManager.default

    init(root: URL, feed: ModFeed) {
        self.root = root
        self.feed = feed
    }

    private func checkRoot() throws {
        let attrs = try files.attributesOfItem(atPath: root.path)
        guard attrs[.type] as? FileAttributeType == .typeDirectory else { throw Failure.unsafe }
    }

    func verified(_ item: StoreListing) throws -> Data {
        try checkRoot()
        let url = root.appending(path: item.filename)
        let attrs = try files.attributesOfItem(atPath: url.path)
        guard attrs[.type] as? FileAttributeType == .typeRegular, attrs[.size] as? Int == item.bytes else {
            throw Failure.invalid
        }
        let bytes = try Data(contentsOf: url)
        try Self.verify(bytes, item)
        return bytes
    }

    static func verify(_ data: Data, _ item: StoreListing) throws {
        guard item.valid, data.count == item.bytes,
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == item.sha256 else {
            throw Failure.invalid
        }
    }

    func inventory() throws -> (ready: Set<String>, outdated: Set<String>) {
        guard files.fileExists(atPath: root.path) else { return ([], []) }
        try checkRoot()
        let names = Set(try files.contentsOfDirectory(atPath: root.path))
        var ready = Set<String>(), outdated = Set<String>()
        for item in feed.items where names.contains(item.filename) {
            if (try? verified(item)) != nil { ready.insert(item.id) }
            else { outdated.insert(item.id) }
        }
        return (ready, outdated)
    }

    func install(_ item: StoreListing) async throws {
        guard let base = feed.source else { throw Failure.offline }
        let url = base.appending(path: item.filename)
        #if DEBUG
        if base.isFileURL {
            try commit(Data(contentsOf: url), for: item)
            return
        }
        #endif
        guard url.scheme == "https", url.host != nil else { throw Failure.offline }
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 90
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (stream, response) = try await session.bytes(from: url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.scheme == "https", http.expectedContentLength <= item.bytes else { throw Failure.failed }
        var buffer = Data()
        buffer.reserveCapacity(item.bytes)
        for try await byte in stream {
            guard buffer.count < item.bytes else { throw Failure.invalid }
            buffer.append(byte)
        }
        try Task.checkCancellation()
        try commit(buffer, for: item)
    }

    func commit(_ data: Data, for item: StoreListing) throws {
        guard feed.items.contains(item) else { throw Failure.invalid }
        try Self.verify(data, item)
        try files.createDirectory(at: root, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try checkRoot()
        try data.write(to: root.appending(path: item.filename), options: .atomic)
    }

    func remove(_ item: StoreListing) throws {
        guard feed.items.contains(item), files.fileExists(atPath: root.path) else { return }
        try checkRoot()
        let url = root.appending(path: item.filename)
        // unlink never recursively removes a directory or follows a file symlink.
        guard unlink(url.path) == 0 || errno == ENOENT else { throw Failure.unsafe }
    }
}
