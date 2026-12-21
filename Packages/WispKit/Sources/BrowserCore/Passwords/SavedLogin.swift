import Foundation

/// One saved sign-in: a site, a username and its password, plus an optional verification-code setup.
/// Value type so the vault, Settings and autofill can pass copies around; the vault encrypts the whole list.
public struct SavedLogin: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// The host the login was saved on, lowercased (for example "github.com" or "accounts.google.com").
    /// It also fills on the same site's other hosts (`LoginSite`).
    public var host: String
    public var username: String
    public var password: String
    public var notes: String
    /// An `otpauth://totp/…` URL when the login has verification codes set up (`OneTimeCode`).
    public var otpAuth: String?
    public var created: Date
    public var modified: Date
    public var lastUsed: Date?

    public init(id: UUID = UUID(), host: String, username: String, password: String, notes: String = "",
                otpAuth: String? = nil, created: Date = Date(), modified: Date? = nil, lastUsed: Date? = nil) {
        self.id = id
        self.host = host.lowercased()
        self.username = username
        self.password = password
        self.notes = notes
        self.otpAuth = otpAuth
        self.created = created
        self.modified = modified ?? created
        self.lastUsed = lastUsed
    }
}
