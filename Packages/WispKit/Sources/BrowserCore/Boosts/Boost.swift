import Foundation

/// One site's customizations ("boost"): elements the user zapped, a font, a page width, colors and custom CSS.
/// No JavaScript, on purpose: CSS can only change how a page looks, so a boost can't break logins or leak data.
/// Stored in `BoostsFile`; decoding fills in defaults for missing keys so new fields never break old files.
public struct Boost: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    /// Lowercased host without "www." ("news.example.com" or "example.com"). Also applies to its subdomains.
    public var site: String
    public var isEnabled: Bool
    /// CSS selectors of zapped elements, hidden with `display: none`.
    public var hiddenSelectors: [String]
    public var font: BoostFont
    public var pageWidth: BoostWidth
    /// Hex color ("#rrggbb") or nil to keep the page's own.
    public var textColor: String?
    /// Hex color ("#rrggbb") or nil to keep the page's own.
    public var backgroundColor: String?
    public var customCSS: String
    public var modified: Date

    public init(id: UUID = UUID(), site: String, isEnabled: Bool = true, hiddenSelectors: [String] = [],
                font: BoostFont = .original, pageWidth: BoostWidth = .original, textColor: String? = nil,
                backgroundColor: String? = nil, customCSS: String = "", modified: Date = Date()) {
        self.id = id
        self.site = site
        self.isEnabled = isEnabled
        self.hiddenSelectors = hiddenSelectors
        self.font = font
        self.pageWidth = pageWidth
        self.textColor = textColor
        self.backgroundColor = backgroundColor
        self.customCSS = customCSS
        self.modified = modified
    }

    private enum CodingKeys: String, CodingKey {
        case id, site, isEnabled, hiddenSelectors, font, pageWidth, textColor, backgroundColor, customCSS, modified
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        site = (try? c.decodeIfPresent(String.self, forKey: .site)) ?? ""
        isEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .isEnabled)) ?? true
        hiddenSelectors = (try? c.decodeIfPresent([String].self, forKey: .hiddenSelectors)) ?? []
        // An unknown font or width (from a newer Wisp) falls back to the original instead of failing.
        font = (try? c.decodeIfPresent(BoostFont.self, forKey: .font)) ?? .original
        pageWidth = (try? c.decodeIfPresent(BoostWidth.self, forKey: .pageWidth)) ?? .original
        textColor = try? c.decodeIfPresent(String.self, forKey: .textColor)
        backgroundColor = try? c.decodeIfPresent(String.self, forKey: .backgroundColor)
        customCSS = (try? c.decodeIfPresent(String.self, forKey: .customCSS)) ?? ""
        modified = (try? c.decodeIfPresent(Date.self, forKey: .modified)) ?? .distantPast
    }

    /// True when nothing is customized, so there's nothing to inject and the boost can be dropped.
    public var isEmpty: Bool {
        hiddenSelectors.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            && font == .original && pageWidth == .original
            && BoostCSS.normalizedColor(textColor ?? "") == nil
            && BoostCSS.normalizedColor(backgroundColor ?? "") == nil
            && customCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// The font choices a boost offers. A short list of system stacks keeps it simple and needs no web fonts.
public enum BoostFont: String, Codable, CaseIterable, Sendable, Identifiable {
    case original, system, serif, rounded, monospaced

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .original: "Original"
        case .system: "System"
        case .serif: "Serif"
        case .rounded: "Rounded"
        case .monospaced: "Monospaced"
        }
    }

    /// The CSS `font-family` value, or nil for the page's own font.
    public var cssFontFamily: String? {
        switch self {
        case .original: nil
        case .system: #"-apple-system, BlinkMacSystemFont, system-ui, "Helvetica Neue", sans-serif"#
        case .serif: #"ui-serif, "New York", Georgia, "Times New Roman", serif"#
        case .rounded: #"ui-rounded, "SF Pro Rounded", -apple-system, system-ui, sans-serif"#
        case .monospaced: #"ui-monospace, "SF Mono", Menlo, Monaco, monospace"#
        }
    }
}

/// Page width choices for a boost: centers the page's body at a comfortable reading width.
public enum BoostWidth: String, Codable, CaseIterable, Sendable, Identifiable {
    case original, narrow, medium, wide

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .original: "Original"
        case .narrow: "Narrow"
        case .medium: "Medium"
        case .wide: "Wide"
        }
    }

    /// The body's maximum width in CSS pixels, or nil to leave it alone.
    public var maxWidth: Int? {
        switch self {
        case .original: nil
        case .narrow: 640
        case .medium: 860
        case .wide: 1100
        }
    }
}
