import Foundation

/// Helpers for writing notes from a page: the key a page's note is saved under, and how a quoted selection
/// is formatted when you send it to your notes.
public enum NoteSite {
    /// The note key for `url`: its lowercased host without "www.", http(s) only. Per host, not per registrable
    /// site, so "docs.example.com" and "mail.example.com" keep separate notes.
    public static func key(for url: URL) -> String? {
        guard let host = LoginSite.host(of: url) else { return nil }
        let key = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return key.isEmpty ? nil : key
    }

    /// The selection as a Markdown quote, followed by where it came from:
    /// "> line one\n> line two\n— Title (https://…)\n". Blank lines inside the quote become ">".
    public static func quote(_ selection: String, title: String, url: URL) -> String {
        let lines = selection.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
            .map { line -> String in
                var line = String(line)
                while line.last?.isWhitespace == true { line.removeLast() }
                return line.isEmpty ? ">" : "> " + line
            }
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = title.isEmpty ? url.absoluteString : "\(title) (\(url.absoluteString))"
        return (lines + ["— " + source]).joined(separator: "\n") + "\n"
    }

    /// `text` with `addition` added at the end, separated by a blank line when `text` isn't empty.
    public static func appending(_ addition: String, to text: String) -> String {
        if text.isEmpty || text.hasSuffix("\n\n") { return text + addition }
        return text + (text.hasSuffix("\n") ? "\n" : "\n\n") + addition
    }
}
