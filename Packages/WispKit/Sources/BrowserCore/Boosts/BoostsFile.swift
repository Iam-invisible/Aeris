import Foundation

/// The on-disk list of boosts (one small JSON file). A plain file keeps boosts easy to back up and costs nothing
/// until the feature is used. Dates are stored as seconds since 1970, like the password vault.
public struct BoostsFile: Codable, Equatable, Sendable {
    public var boosts: [Boost]

    public init(boosts: [Boost] = []) {
        self.boosts = boosts
    }

    private enum CodingKeys: String, CodingKey { case boosts }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        boosts = (try? c.decodeIfPresent([Boost].self, forKey: .boosts)) ?? []
    }

    /// Reads the file at `url`. A missing file is an empty list; a damaged one throws.
    public static func load(from url: URL) throws -> BoostsFile {
        guard FileManager.default.fileExists(atPath: url.path) else { return BoostsFile() }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try decoder.decode(BoostsFile.self, from: Data(contentsOf: url))
    }

    /// Writes the file atomically, creating its folder if needed.
    public func save(to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .secondsSince1970
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
