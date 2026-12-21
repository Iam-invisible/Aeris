import BrowserCore
import Foundation

/// A single request drives the manual check, the update offer or a look back at the installed release.
enum UpdatePrompt: Identifiable {
    case check, notes, available(AerisRelease), installed(AerisRelease)
    var id: String {
        switch self {
        case .check: "check"
        case .notes: "notes"
        case .available(let release), .installed(let release): release.version.tag
        }
    }
}

/// Shared by all windows. Persist only check timing and release choices, never browsing data.
@MainActor
struct AppUpdates {
    static let preference = "aeris.updates.automatic"
    static let installed = AerisVersion(Bundle.main.object(forInfoDictionaryKey: "AerisReleaseTag") as? String
        ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0")
    let version: AerisVersion
    let defaults: UserDefaults
    let fetch: @Sendable () async throws -> [AerisRelease]

    init(version: AerisVersion, defaults: UserDefaults = .standard,
         fetch: @escaping @Sendable () async throws -> [AerisRelease] = AppUpdates.github) {
        self.version = version
        self.defaults = defaults
        self.fetch = fetch
    }

    private nonisolated static func github() async throws -> [AerisRelease] {
        let url = URL(string: "https://api.github.com/repos/Iam-invisible/Aeris/releases?per_page=20")!
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Aeris-Update-Check", forHTTPHeaderField: "User-Agent")
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 20
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              response.url == url else { throw URLError(.badServerResponse) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 6_000_000 else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        let releases = try AerisRelease.decode(data)
        guard !releases.isEmpty else { throw URLError(.cannotParseResponse) }
        return releases
    }

    func skip(_ release: AerisRelease) {
        defaults.set(release.version.tag, forKey: "aeris.updates.skipped")
    }

    func recordCheck(at date: Date = Date()) {
        defaults.set(date, forKey: "aeris.updates.checked")
        defaults.set(version.tag, forKey: "aeris.updates.version")
        defaults.removeObject(forKey: "aeris.updates.failed")
    }

    func automatic(now: Date = Date()) async -> UpdatePrompt? {
        let lastVersion = defaults.string(forKey: "aeris.updates.version").flatMap(AerisVersion.init)
        let last = defaults.object(forKey: "aeris.updates.checked") as? Date
        if lastVersion == version, let last, (0..<21_600).contains(now.timeIntervalSince(last)) { return nil }
        if let failed = defaults.object(forKey: "aeris.updates.failed") as? Date,
           (0..<900).contains(now.timeIntervalSince(failed)) { return nil }
        guard let releases = try? await fetch() else {
            if !Task.isCancelled { defaults.set(now, forKey: "aeris.updates.failed") }
            return nil
        }
        guard !Task.isCancelled else { return nil }
        recordCheck(at: now)
        if let newer = AerisRelease.newest(in: releases, after: version),
           newer.version.tag != defaults.string(forKey: "aeris.updates.skipped") {
            return .available(newer)
        }
        if let lastVersion, version > lastVersion, let current = releases.first(where: { $0.version == version }) {
            return .installed(current)
        }
        return nil
    }
}
