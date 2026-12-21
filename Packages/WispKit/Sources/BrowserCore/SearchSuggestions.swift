import Foundation

public extension SearchEngine {
    /// OpenSearch-style suggestion endpoint, or nil if the engine doesn't offer a public one.
    func suggestionsURL(for query: String) -> URL? {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "+&=#?/")
        let q = query.addingPercentEncoding(withAllowedCharacters: allowed) ?? query
        let string: String? = switch self {
        case .google: "https://suggestqueries.google.com/complete/search?client=firefox&q=\(q)"
        case .duckDuckGo: "https://duckduckgo.com/ac/?q=\(q)&type=list"
        case .bing: "https://api.bing.com/osjson.aspx?query=\(q)"
        case .brave: "https://search.brave.com/api/suggest?q=\(q)"
        case .ecosia: "https://ac.ecosia.org/autocomplete?q=\(q)&type=list"
        case .kagi, .startpage: nil
        }
        return string.flatMap(URL.init(string:))
    }
}

/// Fetches search suggestions while typing. **Off by default** because it sends what you type to the
/// search engine. It uses an ephemeral session (no cookies), so suggestions aren't tied to your account.
public final class SearchSuggestionService: Sendable {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        session = URLSession(configuration: config)
    }

    /// `through` is the window's proxied session when its Space has a proxy, so what you type reaches the
    /// search engine from the proxy's address, like the search itself will.
    public func suggestions(for query: String, engine: SearchEngine, through proxied: URLSession? = nil) async -> [String] {
        guard let url = engine.suggestionsURL(for: query),
              let (data, _) = try? await (proxied ?? session).data(from: url) else { return [] }
        return Self.parse(data)
    }

    /// OpenSearch format: `["query", ["suggestion 1", "suggestion 2", …], …]`.
    public static func parse(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [Any], json.count >= 2,
              let list = json[1] as? [String] else { return [] }
        return list
    }
}
