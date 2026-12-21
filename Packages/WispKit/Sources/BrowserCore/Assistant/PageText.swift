import Foundation

/// The page the assistant is reading: its title, address and readable text, taken from the web view.
public struct PageText: Equatable, Sendable {
    public var title: String
    public var url: URL?
    public var text: String

    public init(title: String, url: URL?, text: String) {
        self.title = title
        self.url = url
        self.text = text
    }
}
