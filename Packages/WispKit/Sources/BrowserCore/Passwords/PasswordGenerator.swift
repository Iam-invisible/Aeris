import Foundation

/// Makes strong passwords to suggest on sign-up forms, in the same shape as Apple Passwords
/// ("abcdef-ghijkm-nopqrs"): easy to read aloud, accepted by nearly every site's rules, about 90 bits of entropy.
public enum PasswordGenerator {
    private static let lowercase = Array("abcdefghijkmnopqrstuvwxyz")   // no "l"
    private static let uppercase = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")    // no "I" or "O"
    private static let digits = Array("23456789")                       // no "0" or "1"

    /// A new strong password from the system's secure random source.
    public static func strong() -> String {
        var rng = SystemRandomNumberGenerator()
        return strong(using: &rng)
    }

    /// Three groups of six joined by "-": lowercase letters with exactly one uppercase letter and one digit at
    /// random positions. Takes a generator so tests can be repeatable.
    public static func strong<R: RandomNumberGenerator>(using rng: inout R) -> String {
        var characters = (0..<18).map { _ in lowercase.randomElement(using: &rng)! }
        let upperIndex = Int.random(in: 0..<18, using: &rng)
        var digitIndex = Int.random(in: 0..<17, using: &rng)
        if digitIndex >= upperIndex { digitIndex += 1 }
        characters[upperIndex] = uppercase.randomElement(using: &rng)!
        characters[digitIndex] = digits.randomElement(using: &rng)!
        return [0, 6, 12].map { String(characters[$0..<$0 + 6]) }.joined(separator: "-")
    }
}
