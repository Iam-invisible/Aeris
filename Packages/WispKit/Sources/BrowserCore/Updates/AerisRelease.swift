import Foundation

/// A public Aeris release tag. A stable build follows all previews of that version.
public struct AerisVersion: Comparable, Sendable {
    private let parts: [Int]
    public let preview: Int?
    fileprivate var number: String { parts.map(String.init).joined(separator: ".") }
    public var label: String { number + (preview.map { " Preview \($0)" } ?? "") }
    public var tag: String { "v" + number + (preview.map { "-preview.\($0)" } ?? "") }

    public init?(_ tag: String) {
        let text = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        let fields = text.components(separatedBy: "-preview.")
        func integer(_ value: String) -> Int? {
            guard let n = Int(value), n >= 0, String(n) == value else { return nil }
            return n
        }
        let core = fields[0].components(separatedBy: ".")
        parts = core.compactMap(integer)
        guard core.count == 3, parts.count == 3, fields.count <= 2 else { return nil }
        if fields.count == 2 {
            guard let n = integer(fields[1]), n > 0 else { return nil }
            preview = n
        } else { preview = nil }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.parts != rhs.parts { return lhs.parts.lexicographicallyPrecedes(rhs.parts) }
        guard let left = lhs.preview else { return false }
        return rhs.preview.map { left < $0 } ?? true
    }
}

/// Only published Mac builds from the Aeris repository can produce a download action.
public struct AerisRelease: Sendable, Equatable {
    public let version: AerisVersion
    public let notes: String
    public let page: URL
    public let download: URL
    public let size: Int
    public let digest: String?

    private struct Record: Decodable {
        struct Asset: Decodable { let name: String, state: String, size: Int, digest: String? }
        let tag_name: String
        let draft, prerelease: Bool
        let body: String?
        let assets: [Asset]
    }

    public static func decode(_ data: Data) throws -> [Self] {
        try JSONDecoder().decode([Record].self, from: data).compactMap { record in
            let tag = record.tag_name
            guard !record.draft, let version = AerisVersion(tag),
                  !record.prerelease || version.preview != nil else { return nil }
            let allowed = ["Aeris-macOS.zip", "Aeris-\(version.number).dmg", "Aeris.dmg"]
            let names = record.assets.filter { $0.state == "uploaded" && $0.size > 0 }.map(\.name)
            guard let name = allowed.first(where: names.contains), let asset = record.assets.first(where: { $0.name == name }) else { return nil }
            let base = "https://github.com/Iam-invisible/Aeris/releases/"
            guard let page = URL(string: base + "tag/" + tag),
                  let download = URL(string: base + "download/" + tag + "/" + name) else { return nil }
            return Self(version: version, notes: highlights(record.body ?? ""), page: page, download: download,
                        size: asset.size, digest: asset.digest)
        }
    }

    public static func newest(in releases: [Self], after installed: AerisVersion) -> Self? {
        releases.filter { $0.version > installed && (installed.preview != nil || $0.version.preview == nil) }
            .max { $0.version < $1.version }
    }

    /// Render release text without executing markup, links or images supplied by a release body.
    static func highlights(_ body: String) -> String {
        var lines = [String]()
        var section = false
        for raw in body.components(separatedBy: .newlines) {
            var text = raw.trimmingCharacters(in: .whitespaces)
            let heading = text.hasPrefix("#")
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: "#* "))
            let lower = text.lowercased().replacingOccurrences(of: "’", with: "'")
            if ["what's new", "what's changed", "whats new"].contains(lower) {
                lines.removeAll()
                section = true
                continue
            }
            if heading && section && !raw.hasPrefix("###") { break }
            if lower.hasPrefix("sha-256") || lower.hasPrefix("full changelog") || lower.hasPrefix("```") { break }
            if text.isEmpty || lower.hasPrefix("[download") || lower.hasPrefix("quit aeris")
                || (heading && lower.hasPrefix("aeris ")) { continue }
            if text.hasPrefix("- ") { text = "• " + text.dropFirst(2) }
            lines.append(text.replacingOccurrences(of: #"!?\[([^\]]*)\]\([^)]+\)"#, with: "$1",
                                                   options: .regularExpression)
                .replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: ""))
        }
        return String(lines.joined(separator: "\n\n").prefix(4000))
    }
}
