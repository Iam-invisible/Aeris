import Foundation

/// The signed app contains only these descriptions and content pins. A listing never grants installation.
public struct StoreListing: Codable, Sendable, Identifiable, Equatable {
    public enum Kind: String, Codable, Sendable {
        case style, automatic, action, browserSounds, keyboardSounds, ambience, native, search, rules
    }

    public let id: String
    public let title: String
    public let summary: String
    public let symbol: String
    public let category: String
    public let tags: [String]
    public let kind: Kind
    public let bytes: Int
    public let sha256: String

    public var filename: String { id + ".wispmod" }

    public var valid: Bool {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-")
        return (1...80).contains(id.utf8.count) && id.first != "." && !id.contains("..")
            && id.unicodeScalars.allSatisfy(allowed.contains)
            && (1...16_777_216).contains(bytes) && sha256.count == 64
            && sha256.allSatisfy { $0.isASCII && $0.isHexDigit }
    }

    /// Rank locally by shared interests. Never suggest another choice in the same exclusive slot.
    public static func recommendations(in catalog: [Self], installed: Set<String>, limit: Int = 4) -> [Self] {
        let owned = catalog.filter { installed.contains($0.id) }
        let interests = owned.flatMap(\.tags)
        let occupied = Set(owned.compactMap(\.slot))
        return catalog.compactMap { item -> (Self, Int)? in
            guard !installed.contains(item.id), !occupied.contains(item.slot ?? "") else { return nil }
            let score = interests.filter { item.tags.contains($0) }.count
            return score > 0 ? (item, score) : nil
        }.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 > $1.1 }
            .prefix(max(0, limit)).map(\.0)
    }

    public var slot: String? {
        switch kind {
        case .browserSounds, .keyboardSounds, .ambience: kind.rawValue
        case .style where id.hasPrefix("filter.") || id.hasPrefix("spotify."): category
        default: nil
        }
    }
}
