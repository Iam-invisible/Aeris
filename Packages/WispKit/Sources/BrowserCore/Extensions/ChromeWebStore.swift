import Foundation

/// Where Chrome Web Store extensions come from: reading an extension's id from a store page, and the
/// addresses of Google's update service, which serves the signed `.crx` package and newer versions.
/// Pure, so it's unit-tested. The download itself is in the Extensions module.
public enum ChromeWebStore {
    /// The Chrome version we tell the store we are. Some extensions only offer packages to recent Chromes.
    public static let chromeVersion = "143.0.0.0"
    static let updateService = "https://clients2.google.com/service/update2/crx"

    /// True for a Chrome extension id: 32 letters from a to p.
    public static func isExtensionID(_ text: String) -> Bool {
        text.count == 32 && text.allSatisfy { ("a"..."p").contains($0) }
    }

    /// The extension id of a store page ("chromewebstore.google.com/detail/name/<id>", or the older
    /// "chrome.google.com/webstore/detail/..."), or nil for any other page.
    public static func extensionID(from url: URL?) -> String? {
        guard let url, ["http", "https"].contains(url.scheme?.lowercased()),
              let host = url.host()?.lowercased() else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }
        let detail: ArraySlice<String>
        switch host {
        case "chromewebstore.google.com":
            guard parts.first == "detail" else { return nil }
            detail = parts.dropFirst()
        case "chrome.google.com":
            guard parts.count > 1, parts[0] == "webstore", parts[1] == "detail" else { return nil }
            detail = parts.dropFirst(2)
        default:
            return nil
        }
        // The id is the last part ("detail/<slug>/<id>"), or the only one ("detail/<id>").
        guard let candidate = detail.prefix(2).last?.lowercased(), isExtensionID(candidate) else { return nil }
        return candidate
    }

    /// The address of the newest signed package for an extension.
    public static func downloadURL(id: String) -> URL {
        url(["response": "redirect"], extensions: ["id=\(id)&installsource=ondemand&uc"])
    }

    /// One request that asks whether any of these extensions has a newer version.
    public static func updateCheckURL(_ installed: [(id: String, version: String)]) -> URL {
        url([:], extensions: installed.map { "id=\($0.id)&v=\($0.version)&uc" })
    }

    /// The service wants each extension as one `x` parameter whose own `&` and `=` are escaped.
    private static func url(_ extra: [String: String], extensions: [String]) -> URL {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+")
        func escape(_ text: String) -> String { text.addingPercentEncoding(withAllowedCharacters: allowed) ?? text }
        var query = extra.sorted { $0.key < $1.key }.map { "\($0.key)=\(escape($0.value))" }
        query += ["prodversion=\(chromeVersion)", "acceptformat=crx3"]
        query += extensions.map { "x=\(escape($0))" }
        return URL(string: updateService + "?" + query.joined(separator: "&"))!
    }
}

/// An available update from the update service's reply.
public struct ExtensionUpdate: Equatable, Sendable {
    public var id: String
    public var version: String
    public var packageURL: URL
}

/// Reads the update service's XML reply (`<app appid=…><updatecheck status="ok" codebase=… version=…/>`).
public enum ExtensionUpdateResponse {
    public static func updates(from data: Data) -> [ExtensionUpdate] {
        let delegate = UpdateXMLDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.updates
    }
}

private final class UpdateXMLDelegate: NSObject, XMLParserDelegate {
    var updates: [ExtensionUpdate] = []
    private var currentApp: String?

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?,
                attributes: [String: String] = [:]) {
        switch name {
        case "app":
            currentApp = attributes["appid"]
        case "updatecheck":
            guard let id = currentApp, attributes["status"] == "ok", let version = attributes["version"],
                  let codebase = attributes["codebase"], let url = URL(string: codebase),
                  url.scheme?.lowercased() == "https" else { return }
            updates.append(ExtensionUpdate(id: id, version: version, packageURL: url))
        default:
            break
        }
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "app" { currentApp = nil }
    }
}

/// Extension version numbers ("1.2.10"): up to four dot-separated numbers, compared part by part.
public enum ExtensionVersion {
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let a = parts(candidate), b = parts(current)
        for index in 0..<max(a.count, b.count) {
            let x = index < a.count ? a[index] : 0, y = index < b.count ? b[index] : 0
            if x != y { return x > y }
        }
        return false
    }

    private static func parts(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0) ?? 0 }
    }
}
