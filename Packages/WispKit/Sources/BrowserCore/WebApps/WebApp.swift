import Foundation

/// A site turned into its own Dock app. Wisp writes a small launcher .app for it; this is the record of what
/// that app opens, so the launcher and the browser agree on its name, start page and bundle identifier.
public struct WebApp: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var startURL: URL
    public var created: Date

    public init(id: UUID = UUID(), name: String, startURL: URL, created: Date = Date()) {
        self.id = id
        self.name = name
        self.startURL = startURL
        self.created = created
    }

    private enum CodingKeys: String, CodingKey { case id, name, startURL, created }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        startURL = try c.decode(URL.self, forKey: .startURL)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? startURL.host() ?? "Web App"
        created = (try? c.decodeIfPresent(Date.self, forKey: .created)) ?? .distantPast
    }

    /// The registrable site the app belongs to ("mail.example.com" → "example.com"), or nil for a non-web URL.
    public var site: String? {
        LoginSite.host(of: startURL).map(LoginSite.site(forHost:))
    }

    /// A stable bundle identifier for the launcher app, so the Dock and notifications keep track of it.
    public var bundleIdentifier: String {
        "com.wisp.webapp." + id.uuidString.lowercased().replacingOccurrences(of: "-", with: "")
    }
}
