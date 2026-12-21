import Foundation

/// Spots passwords worth changing: weak ones (short, common, simple patterns) and ones reused across sites.
/// Runs entirely on the Mac with a small built-in list, so checking never sends a password anywhere.
public enum PasswordStrength {
    /// Which logins have a weak password and which share a password with another site.
    public struct Report: Sendable, Equatable {
        public var weak: Set<UUID>
        public var reused: Set<UUID>

        public init(weak: Set<UUID> = [], reused: Set<UUID> = []) {
            self.weak = weak
            self.reused = reused
        }
    }

    /// True for passwords that are easy to guess: under 8 characters, very common, one kind of character and
    /// under 12, a keyboard or alphabet run, or one short chunk repeated.
    public static func isWeak(_ password: String) -> Bool {
        let characters = Array(password)
        guard characters.count >= 8 else { return true }
        let lowered = password.lowercased()
        if common.contains(lowered) { return true }
        if characterClasses(in: password) == 1 && characters.count < 12 { return true }
        if isRun(Array(lowered)) || isRepeatedChunk(Array(lowered)) { return true }
        return false
    }

    /// Logins whose password is also used by a login on a different site.
    public static func reused(in logins: [SavedLogin]) -> Set<UUID> {
        var byPassword: [String: [SavedLogin]] = [:]
        for login in logins where !login.password.isEmpty {
            byPassword[login.password, default: []].append(login)
        }
        var result: Set<UUID> = []
        for group in byPassword.values where group.count > 1 {
            let sites = Set(group.map { LoginSite.site(forHost: $0.host) })
            if sites.count > 1 { result.formUnion(group.map(\.id)) }
        }
        return result
    }

    public static func report(_ logins: [SavedLogin]) -> Report {
        Report(weak: Set(logins.filter { isWeak($0.password) }.map(\.id)), reused: reused(in: logins))
    }

    // MARK: - Patterns

    private static func characterClasses(in password: String) -> Int {
        var lower = false, upper = false, digit = false, other = false
        for character in password {
            if character.isLowercase { lower = true }
            else if character.isUppercase { upper = true }
            else if character.isNumber { digit = true }
            else { other = true }
        }
        return [lower, upper, digit, other].filter { $0 }.count
    }

    /// Rows people type straight along, forwards or backwards.
    private static let runs = [
        "abcdefghijklmnopqrstuvwxyz", "01234567890", "qwertyuiopasdfghjklzxcvbnm",
        "1qaz2wsx3edc4rfv5tgb6yhn7ujm8ik9ol0p", "qazwsxedcrfvtgbyhnujmikolp", "azertyuiopqsdfghjklmwxcvbn",
        "qwertzuiopasdfghjklyxcvbnm",
    ]

    /// The whole password is a straight run along the alphabet, digits or a keyboard row (either direction).
    private static func isRun(_ characters: [Character]) -> Bool {
        let text = String(characters)
        if runs.contains(where: { $0.contains(text) || String($0.reversed()).contains(text) }) { return true }
        // Any constant step of ±1 in code points (e.g. "abcdefgh", "87654321", "nopqrstu").
        let values = characters.compactMap { $0.unicodeScalars.count == 1 ? Int($0.unicodeScalars.first!.value) : nil }
        guard values.count == characters.count, values.count > 1 else { return false }
        let step = values[1] - values[0]
        guard abs(step) == 1 else { return false }
        return zip(values, values.dropFirst()).allSatisfy { $1 - $0 == step }
    }

    /// One to three characters repeated to fill the password ("aaaaaaaa", "abcabcabc", "12121212").
    private static func isRepeatedChunk(_ characters: [Character]) -> Bool {
        for size in 1...3 where characters.count > size {
            let chunk = characters[0..<size]
            if characters.indices.allSatisfy({ characters[$0] == chunk[$0 % size] }) { return true }
        }
        return false
    }

    /// Very common passwords (lowercased), from public breach frequency lists.
    static let common: Set<String> = [
        "password", "password1", "password12", "password123", "password1234", "passw0rd", "p@ssw0rd", "p@ssword",
        "pa$$word", "passwort", "motdepasse", "contraseña", "12345678", "123456789", "1234567890", "12345678910",
        "11111111", "00000000", "88888888", "87654321", "123123123", "12341234", "11223344", "1q2w3e4r",
        "1q2w3e4r5t", "1q2w3e4r5t6y", "q1w2e3r4", "q1w2e3r4t5", "1qaz2wsx", "1qazxsw2", "zaq12wsx", "zaq1zaq1",
        "qwerty123", "qwertyui", "qwertyuiop", "qwerty12", "qwerty1234", "qwer1234", "asdfghjkl", "asdf1234",
        "zxcvbnm1", "abcd1234", "abc12345", "abc123456", "abcdefg1", "a1b2c3d4", "aa123456", "iloveyou",
        "iloveyou1", "iloveyou2", "letmein1", "letmein123", "welcome1", "welcome123", "welcome2024",
        "welcome2025", "welcome2026", "admin123", "admin1234", "administrator", "adminadmin", "rootroot",
        "changeme", "changeme1", "trustno1", "football", "football1", "baseball", "basketball", "superman",
        "batman123", "spiderman", "starwars", "pokemon1", "princess", "princess1", "sunshine", "sunshine1",
        "whatever", "computer", "internet", "monkey123", "dragon123", "master123", "mustang1", "michelle",
        "jennifer", "jordan23", "charlie1", "shadow123", "freedom1", "liverpool", "chelsea1", "arsenal1",
        "manchester", "barcelona", "midnight", "butterfly", "chocolate", "december", "november", "september",
        "lovelove", "loveyou1", "babygirl", "babygirl1", "fuckyou1", "asshole1", "hello123", "helloworld",
        "hellohello", "goodluck", "blink182", "master12", "access14", "1password", "secret12", "secret123",
        "mypassword", "mypass123", "newpassword", "test1234", "testtest", "test12345", "google123", "facebook",
        "facebook1", "linkedin", "dropbox1", "samsung1", "default1", "guest123", "login123", "qwerty",
        "123456", "letmein", "admin", "welcome", "monkey", "dragon", "master", "shadow", "michael", "jessica",
        "ashley", "qazwsxedc", "zxcvbnm", "asdfasdf", "q1w2e3r4t5y6", "1234qwer", "7777777", "senha123",
        "azerty123", "soleil123", "hallo123", "schalke04", "killer123", "matrix123", "summer2024",
        "summer2025", "summer2026", "winter2024", "winter2025", "winter2026", "spring2025", "autumn2025",
        "january1", "corvette", "mercedes", "ferrari1", "harley1", "yankees1", "cowboys1", "steelers",
        "eagles123", "thunder1", "pepper123", "ginger12", "jasmine1", "cookie123", "flower123", "purple123",
    ]
}
