import Foundation

/// One rule in WebKit's content-blocker JSON format (what `WKContentRuleListStore` compiles).
/// It lives in BrowserCore so filter-list conversion stays pure and testable, without WebKit.
/// Format reference: https://developer.apple.com/documentation/safariservices/creating-a-content-blocker
public struct ContentBlockerRule: Hashable, Sendable {
    public enum ActionType: String, Sendable {
        case block
        case cssDisplayNone = "css-display-none"
        case ignorePreviousRules = "ignore-previous-rules"
    }

    public enum LoadType: String, Sendable {
        case firstParty = "first-party"
        case thirdParty = "third-party"
    }

    public enum LoadContext: String, Sendable {
        case topFrame = "top-frame"
        case childFrame = "child-frame"
    }

    /// A WebKit regular expression (a small subset: no `|`, no `{n}`, ASCII only) matched against the URL.
    public var urlFilter: String
    public var caseSensitive = false
    /// WebKit resource types (`script`, `image`, `style-sheet`, `fetch`, `document`, `popup`, …). Empty = all.
    public var resourceTypes: [String] = []
    public var loadType: LoadType?
    public var loadContext: [LoadContext] = []
    /// Page domains, as WebKit wants them (`*example.com` also matches subdomains). WebKit allows only one of
    /// `ifDomain`/`unlessDomain` per rule.
    public var ifDomain: [String] = []
    public var unlessDomain: [String] = []
    public var action: ActionType
    /// For `cssDisplayNone`.
    public var selector: String?

    public init(urlFilter: String, action: ActionType, selector: String? = nil) {
        self.urlFilter = urlFilter
        self.action = action
        self.selector = selector
    }

    /// The rule as a JSON object. Written by hand because it's ~10x faster than `JSONEncoder` for the
    /// 100k+ rules a full set of filter lists produces.
    public func appendJSON(to out: inout String) {
        out += #"{"trigger":{"url-filter":"#
        Self.appendString(urlFilter, to: &out)
        if caseSensitive { out += #","url-filter-is-case-sensitive":true"# }
        if !resourceTypes.isEmpty { Self.appendArray(#","resource-type":"#, resourceTypes, to: &out) }
        if let loadType { out += #","load-type":[""# + loadType.rawValue + #""]"# }
        if !loadContext.isEmpty { Self.appendArray(#","load-context":"#, loadContext.map(\.rawValue), to: &out) }
        if !ifDomain.isEmpty { Self.appendArray(#","if-domain":"#, ifDomain, to: &out) }
        if !unlessDomain.isEmpty { Self.appendArray(#","unless-domain":"#, unlessDomain, to: &out) }
        out += #"},"action":{"type":""# + action.rawValue + "\""
        if let selector {
            out += #","selector":"#
            Self.appendString(selector, to: &out)
        }
        out += "}}"
    }

    private static func appendArray(_ key: String, _ values: [String], to out: inout String) {
        out += key + "["
        for (i, value) in values.enumerated() {
            if i > 0 { out += "," }
            appendString(value, to: &out)
        }
        out += "]"
    }

    private static func appendString(_ value: String, to out: inout String) {
        out += "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
    }
}

extension Array where Element == ContentBlockerRule {
    /// The rules as one WebKit content-blocker JSON document.
    public func contentBlockerJSON() -> String {
        var out = "["
        out.reserveCapacity(count * 120)
        for (i, rule) in enumerated() {
            if i > 0 { out += "," }
            rule.appendJSON(to: &out)
        }
        out += "]"
        return out
    }
}
