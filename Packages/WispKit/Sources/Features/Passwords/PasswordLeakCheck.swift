import BrowserCore
import CryptoKit
import Foundation

/// Looks passwords up in Have I Been Pwned's list of passwords seen in data breaches, without sending them: each
/// is hashed with SHA-1 on the Mac, only the hash's first five characters go out, and the answer (every leaked
/// hash with that start, padded so its size says nothing) is searched here. Runs only when you ask, from
/// Settings ▸ Passwords. See DECISIONS.md "Leaked password check".
public enum PasswordLeakCheck {
    /// Fetches one range's text. Swapped out in tests so they never touch the network.
    public typealias Fetch = @Sendable (URL) async throws -> String

    /// How many ranges are asked for at once.
    static let parallelRequests = 6

    /// The password's SHA-1, uppercase hex: the form the service uses.
    public static func hash(_ password: String) -> String {
        Insecure.SHA1.hash(data: Data(password.utf8)).map { String(format: "%02X", $0) }.joined()
    }

    /// Which of `hashes` were seen in breaches, and how many times. One request per distinct prefix; throws if
    /// any request fails, so a half-finished check is never shown as "none leaked".
    public static func leaked(_ hashes: Set<String>, fetch: @escaping Fetch = live) async throws -> [String: Int] {
        var byPrefix: [String: [String]] = [:]
        for hash in hashes {
            guard let parts = PwnedPasswords.split(hash: hash) else { continue }
            byPrefix[parts.prefix, default: []].append(parts.suffix)
        }
        var result: [String: Int] = [:]
        let prefixes = byPrefix.keys.sorted()
        for start in stride(from: 0, to: prefixes.count, by: parallelRequests) {
            let batch = prefixes[start..<min(start + parallelRequests, prefixes.count)]
            try await withThrowingTaskGroup(of: (String, [String: Int]).self) { group in
                for prefix in batch {
                    group.addTask { (prefix, PwnedPasswords.parse(try await fetch(PwnedPasswords.rangeURL(prefix: prefix)))) }
                }
                for try await (prefix, counts) in group {
                    for suffix in byPrefix[prefix] ?? [] {
                        if let count = counts[suffix] { result[prefix + suffix] = count }
                    }
                }
            }
        }
        return result
    }

    /// The real request: no cookies or cache (an ephemeral session), padded answers, a plain user agent.
    public static let live: Fetch = { url in
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("true", forHTTPHeaderField: "Add-Padding")
        request.setValue(Brand.name, forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return String(decoding: data, as: UTF8.self)
    }

    private static let session = URLSession(configuration: .ephemeral)
}
