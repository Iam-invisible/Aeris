import Foundation

/// Spicetify's class map (`css-map.json` in spicetify-cli), read backwards, so CSS written for Spicetify reaches
/// Spotify's web player.
///
/// Why: Spotify ships its class names scrambled (`.L6IwYSgXPAr7UR5vlZSa`). On the desktop app Spicetify rewrites
/// them to readable names (`.main-nowPlayingBar-container`) and themes and snippets are written against those. The web
/// player runs the same front end with the same scrambled names, so swapping each readable name back for the names
/// it stands for makes most of a theme's rules match again. The map holds a name's older scrambled names too, so a
/// rule keeps working across Spotify releases until one renames it for good.
public struct SpicetifyClassMap: Equatable, Sendable {
    /// Readable name → the scrambled names it stands for.
    public let hashes: [String: [String]]

    public init(hashes: [String: [String]]) { self.hashes = hashes }

    /// Reads `css-map.json` (scrambled name → readable name). Nil when it isn't that shape.
    public init?(json: Data) {
        guard let map = try? JSONDecoder().decode([String: String].self, from: json), !map.isEmpty else { return nil }
        var hashes: [String: [String]] = [:]
        for (hash, name) in map where Self.isClassName(hash) && Self.isClassName(name) {
            hashes[name, default: []].append(hash)
        }
        self.hashes = hashes.mapValues { $0.sorted() }
    }

    public var isEmpty: Bool { hashes.isEmpty }

    /// `css` with every readable class name it knows written as `:is(.readable, .scrambled…)`: the rule matches
    /// either, and `:is()` keeps its weight the same as one class. Text in `url(…)`, strings and comments is left as
    /// it is, so a file name like `cover.main-view.png` isn't touched.
    public func translate(_ css: String) -> String {
        guard !hashes.isEmpty else { return css }
        var out = ""
        out.reserveCapacity(css.utf8.count + css.utf8.count / 4)
        let chars = Array(css.unicodeScalars)
        var i = 0
        func copy(until end: Int) {
            out.unicodeScalars.append(contentsOf: chars[i..<min(end, chars.count)])
            i = min(end, chars.count)
        }
        while i < chars.count {
            let c = chars[i]
            // Comments and strings.
            if c == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                var j = i + 2
                while j + 1 < chars.count, !(chars[j] == "*" && chars[j + 1] == "/") { j += 1 }
                copy(until: j + 2)
                continue
            }
            if c == "\"" || c == "'" {
                var j = i + 1
                while j < chars.count, chars[j] != c, chars[j] != "\n" {
                    if chars[j] == "\\" { j += 1 }
                    j += 1
                }
                copy(until: j + 1)
                continue
            }
            // url(…)
            if c == "u" || c == "U", i + 3 < chars.count, String(String.UnicodeScalarView(chars[i..<i + 4])).lowercased() == "url(" {
                var j = i + 4
                while j < chars.count, chars[j] != ")" { j += 1 }
                copy(until: j + 1)
                continue
            }
            // A class: "." then a name that starts with a letter, "_" or "-" (so "1.5em" isn't one).
            if c == ".", i + 1 < chars.count, Self.isNameStart(chars[i + 1]) {
                var j = i + 1
                while j < chars.count, Self.isNameChar(chars[j]) { j += 1 }
                let name = String(String.UnicodeScalarView(chars[i + 1..<j]))
                if let scrambled = hashes[name] {
                    out += ":is(." + name + scrambled.map { ",." + $0 }.joined() + ")"
                    i = j
                } else {
                    copy(until: j)
                }
                continue
            }
            out.unicodeScalars.append(c)
            i += 1
        }
        return out
    }

    private static func isNameStart(_ c: Unicode.Scalar) -> Bool {
        (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || c == "_" || c == "-"
    }

    private static func isNameChar(_ c: Unicode.Scalar) -> Bool {
        isNameStart(c) || (c >= "0" && c <= "9")
    }

    private static func isClassName(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first, isNameStart(first), s.count <= 120 else { return false }
        return s.unicodeScalars.allSatisfy(isNameChar)
    }
}
