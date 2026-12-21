import Foundation

/// Turns a `Boost` into the one stylesheet WebEngine injects into matching pages. Kept pure so the CSS can be
/// tested without a web view. Each zapped selector gets its own rule, so one invalid selector only drops itself
/// instead of the whole stylesheet.
public enum BoostCSS {
    /// The CSS for `boost`, or "" when it's turned off or customizes nothing. Custom CSS goes last, verbatim, so it
    /// can override everything else.
    public static func stylesheet(for boost: Boost) -> String {
        guard boost.isEnabled, !boost.isEmpty else { return "" }
        var rules: [String] = []

        for selector in boost.hiddenSelectors {
            let selector = selector.trimmingCharacters(in: .whitespaces)
            guard isSafeSelector(selector) else { continue }
            rules.append("\(selector) { display: none !important; }")
        }

        if let family = boost.font.cssFontFamily {
            // Leave code and icon fonts alone so code stays monospaced and icons don't turn into letters.
            let keep = [":not(code)", ":not(pre)", ":not(kbd)", ":not(samp)", #":not([class*="icon"])"#,
                        #":not([class*="fa-"])"#, #":not([class*="symbol"])"#].joined()
            rules.append("html, body, body *\(keep) { font-family: \(family) !important; }")
        }

        if let width = boost.pageWidth.maxWidth {
            rules.append("body { max-width: \(width)px !important; margin-left: auto !important; margin-right: auto !important; }")
        }

        var colors: [String] = []
        if let background = normalizedColor(boost.backgroundColor ?? "") {
            colors.append("background-color: \(background) !important;")
        }
        if let text = normalizedColor(boost.textColor ?? "") {
            colors.append("color: \(text) !important;")
        }
        if !colors.isEmpty { rules.append("html, body { \(colors.joined(separator: " ")) }") }

        let custom = boost.customCSS.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { rules.append(custom) }

        return rules.isEmpty ? "" : rules.joined(separator: "\n") + "\n"
    }

    /// Whether `selector` can go into a rule without breaking out of it: non-empty, at most 500 characters, and no
    /// braces, semicolons, "<", "@" or line breaks.
    public static func isSafeSelector(_ selector: String) -> Bool {
        guard !selector.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, selector.count <= 500 else { return false }
        return !selector.contains { "{};<@".contains($0) || $0.isNewline }
    }

    /// "#rgb" or "#rrggbb" (the "#" is optional, any case) as lowercase "#rrggbb", or nil for anything else.
    public static func normalizedColor(_ text: String) -> String? {
        var hex = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if hex.hasPrefix("#") { hex.removeFirst() }
        guard hex.count == 3 || hex.count == 6, hex.allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        if hex.count == 3 { hex = hex.map { "\($0)\($0)" }.joined() }
        return "#" + hex
    }
}
