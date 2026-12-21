import Foundation

/// The one filter every reader shares: Wisp only imports ordinary web pages (http/https with a host).
/// `chrome://`, `file:`, `javascript:` and extension pages are skipped because they wouldn't work here.
enum WebURL {
    static func make(_ string: String?) -> URL? {
        guard let string = string?.trimmingCharacters(in: .whitespacesAndNewlines), !string.isEmpty,
              let url = URL(string: string),
              let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else { return nil }
        return url
    }
}
