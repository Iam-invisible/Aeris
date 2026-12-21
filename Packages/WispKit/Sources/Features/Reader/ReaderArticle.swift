import Foundation

/// An article as Readability extracted it: cleaned-up HTML plus its title and byline. Reader shows this
/// instead of the page.
public struct ReaderArticle: Decodable, Equatable, Sendable {
    public var title: String
    public var byline: String?
    public var siteName: String?
    /// Sanitized article HTML (Readability drops scripts, forms and most attributes).
    public var content: String
    public var excerpt: String?
    /// Characters of text, used for the reading-time estimate.
    public var length: Int
    public var lang: String?
    public var dir: String?

    public init(title: String, byline: String? = nil, siteName: String? = nil, content: String,
                excerpt: String? = nil, length: Int, lang: String? = nil, dir: String? = nil) {
        self.title = title
        self.byline = byline
        self.siteName = siteName
        self.content = content
        self.excerpt = excerpt
        self.length = length
        self.lang = lang
        self.dir = dir
    }

    /// "5 min read", at about 1,400 characters (~230 words) a minute, a typical adult reading speed.
    public var readingTime: String {
        "\(max(1, Int((Double(length) / 1_400).rounded()))) min read"
    }
}
