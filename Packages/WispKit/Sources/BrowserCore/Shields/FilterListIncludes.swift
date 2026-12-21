import Foundation

/// uBlock Origin's lists pull other files from their own folder into themselves with `!#include name.txt`
/// (uBO filters includes its yearly lists, about three times its own size). Without following them, most of
/// such a list is missing. Only plain file names next to the list are allowed, like in uBlock Origin, so a list
/// can't make Wisp fetch anything from elsewhere.
public enum FilterListIncludes {
    /// The files `text` includes, in order, leaving out ones inside a `!#if` block that's off on Wisp
    /// (`filters-mobile.txt`). Invalid names are dropped.
    public static func names(in text: String) -> [String] {
        guard text.contains("!#include") else { return [] }
        var names: [String] = []
        var conditions: [Bool] = []
        for line in text.split(whereSeparator: \.isNewline) {
            if line.hasPrefix("!#if ") {
                conditions.append(ContentBlockerListBuilder.evaluate(line.dropFirst(5)))
            } else if line.hasPrefix("!#else") {
                if let last = conditions.popLast() { conditions.append(!last) }
            } else if line.hasPrefix("!#endif") {
                _ = conditions.popLast()
            } else if !conditions.contains(false), let name = name(of: line), !names.contains(name) {
                names.append(name)
            }
        }
        return names
    }

    /// `text` with each `!#include` line replaced by that file's text, when `included` has it. Lines stay
    /// inside their `!#if` blocks, so the builder still applies the conditions.
    public static func expand(_ text: String, with included: (String) -> String?) -> String {
        guard text.contains("!#include") else { return text }
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            if let name = name(of: line), let body = included(name) {
                result += body
                if !body.hasSuffix("\n") { result += "\n" }
            } else {
                result += line
                result += "\n"
            }
        }
        return result
    }

    /// A plain file name in the same folder: letters, digits, ".", "-" and "_", ending in ".txt".
    public static func isValidName(_ name: String) -> Bool {
        name.hasSuffix(".txt") && !name.hasPrefix(".") && name.count <= 100
            && name.unicodeScalars.allSatisfy { scalar in
                scalar.isASCII && (CharacterSet.alphanumerics.contains(scalar) || "._-".unicodeScalars.contains(scalar))
            }
    }

    private static func name<S: StringProtocol>(of line: S) -> String? {
        guard line.hasPrefix("!#include ") else { return nil }
        let name = line.dropFirst("!#include ".count).trimmingCharacters(in: .whitespacesAndNewlines)
        return isValidName(name) ? name : nil
    }
}

extension FilterListSource {
    /// Only uBlock Origin's own lists have their includes followed. EasyList Cookie includes a uBO-only file
    /// whose rules set consent cookies, often to "accepted", and Wisp only ever rejects (DECISIONS "Cookie
    /// pop-ups"). Standard's YouTube-only slices don't need them either.
    public var followsIncludes: Bool { isTrusted && onlySites == nil }

    /// The list `name` that this one includes: next to it, with its own id so it's downloaded and checked on
    /// its own. Same trust and site limits as this list.
    public func included(_ name: String) -> FilterListSource? {
        guard FilterListIncludes.isValidName(name), let url = URL(string: name, relativeTo: url)?.absoluteURL else { return nil }
        var copy = self
        copy.id = "\(id)+\(name.dropLast(4))"
        copy.name = "\(self.name) (\(name))"
        copy.url = url
        return copy
    }
}
