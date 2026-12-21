import Foundation

/// Reading Have I Been Pwned's Pwned Passwords range API, which the leaked-password check uses. Only the first
/// five characters of a password's SHA-1 hash are sent ("k-anonymity"); the service answers with every leaked
/// hash starting with them, and the match happens on the Mac. Hashing and the request itself live in the
/// Passwords feature (CryptoKit, URLSession); this is the part that can be tested without either.
public enum PwnedPasswords {
    /// The address for one hash prefix.
    public static func rangeURL(prefix: String) -> URL {
        URL(string: "https://api.pwnedpasswords.com/range/\(prefix)")!
    }

    /// A 40-character SHA-1 hex hash split into the 5-character prefix that's sent and the 35-character suffix
    /// that's looked for in the answer, both uppercase. Nil for anything that isn't a SHA-1 hex hash.
    public static func split(hash: String) -> (prefix: String, suffix: String)? {
        let upper = hash.uppercased()
        guard upper.count == 40, upper.allSatisfy({ $0.isHexDigit }) else { return nil }
        return (String(upper.prefix(5)), String(upper.dropFirst(5)))
    }

    /// The answer's lines ("SUFFIX:COUNT"), as suffix → times seen. Padding lines (count 0, added so the answer's
    /// size gives nothing away) and anything malformed are left out.
    public static func parse(_ body: String) -> [String: Int] {
        var counts: [String: Int] = [:]
        for line in body.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: ":")
            guard parts.count == 2, parts[0].count == 35,
                  let count = Int(parts[1].trimmingCharacters(in: .whitespaces)), count > 0 else { continue }
            counts[parts[0].uppercased()] = count
        }
        return counts
    }
}
