import Foundation

/// A search shortcut: typing "!yt cats" in the command bar searches YouTube for "cats" directly.
/// It exists so people can jump straight to a site's own search without going through the default engine,
/// and without sending anything to a third-party bang service (bangs are resolved entirely on device).
public struct Bang: Codable, Equatable, Hashable, Sendable, Identifiable {
    /// Lowercase, without the leading "!" (e.g. "yt").
    public var trigger: String
    /// What the site is called (e.g. "YouTube").
    public var name: String
    /// A search URL where "%s" is replaced by the percent-encoded query.
    public var template: String

    public var id: String { trigger }

    /// Characters allowed in a trigger, so it's always one easy-to-type token.
    private static let triggerCharacters = Set("abcdefghijklmnopqrstuvwxyz0123456789._-")

    public init(trigger: String, name: String, template: String) {
        var cleaned = trigger.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while cleaned.hasPrefix("!") { cleaned.removeFirst() }
        self.trigger = cleaned
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.template = template.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private enum CodingKeys: String, CodingKey { case trigger, name, template }

    /// Decodes through `init` so a hand-edited or older file still gets a normalized trigger.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(trigger: try container.decode(String.self, forKey: .trigger),
                  name: try container.decode(String.self, forKey: .name),
                  template: try container.decode(String.self, forKey: .template))
    }

    /// The search URL for `query`, or the site's home page when the query is empty.
    public func url(for query: String) -> URL? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return homePage }
        // Same encoding as `SearchEngine.searchURL(for:)`: "+" is encoded too, since servers read it as a space.
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=#?/")
        let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: allowed) ?? trimmed
        return URL(string: template.replacingOccurrences(of: "%s", with: encoded))
    }

    /// The template's scheme and host, e.g. https://www.youtube.com/.
    public var homePage: URL? {
        guard let components = templateComponents, let scheme = components.scheme, let host = components.host
        else { return nil }
        var home = URLComponents()
        home.scheme = scheme
        home.host = host
        home.port = components.port
        home.path = "/"
        return home.url
    }

    /// The site's host for display (e.g. "www.youtube.com").
    public var host: String? { templateComponents?.host }

    /// True when the trigger is one simple token and the template is an http(s) URL with a "%s".
    public var isValid: Bool {
        guard !trigger.isEmpty, trigger.allSatisfy(Self.triggerCharacters.contains),
              !name.isEmpty, template.contains("%s"),
              let components = templateComponents,
              let scheme = components.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = components.host, !host.isEmpty
        else { return false }
        return true
    }

    /// The template parsed with a sample query in place of "%s".
    private var templateComponents: URLComponents? {
        URLComponents(string: template.replacingOccurrences(of: "%s", with: "test"))
    }
}
