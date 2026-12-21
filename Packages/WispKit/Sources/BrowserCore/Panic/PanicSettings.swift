import Foundation

/// The page the panic button shows over every window while your tabs are hidden.
public enum PanicPage: String, CaseIterable, Codable, Sendable, Identifiable {
    case wikipedia, khanAcademy, googleDocs, news

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .wikipedia: "Wikipedia"
        case .khanAcademy: "Khan Academy"
        case .googleDocs: "Google Docs"
        case .news: "BBC News"
        }
    }

    public var url: URL {
        switch self {
        case .wikipedia: URL(string: "https://en.wikipedia.org/wiki/Main_Page")!
        case .khanAcademy: URL(string: "https://www.khanacademy.org/")!
        case .googleDocs: URL(string: "https://docs.google.com/document/u/0/")!
        case .news: URL(string: "https://www.bbc.com/news")!
        }
    }
}

/// The panic button's options. Its key is a normal shortcut (`ShortcutAction.panic`), chosen in setup or Settings ▸
/// Shortcuts.
///
/// Why a button at all: like Opera GX's, one key hides every tab, mutes every page and shows something calm, and the
/// same key brings it all back. Nothing is closed or reloaded, so nothing is lost.
public struct PanicSettings: Codable, Equatable, Sendable {
    public var page: PanicPage = .wikipedia

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        page = (try? c.decodeIfPresent(PanicPage.self, forKey: .page)) ?? .wikipedia
    }

    private enum CodingKeys: String, CodingKey { case page }
}
