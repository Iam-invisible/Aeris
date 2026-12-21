import SwiftUI

/// Wisp's type: Sage's plain SF Pro, light in weight and set tight, for every heading in the app.
///
/// Why: Sage (DECISIONS.md "Sage's type everywhere") replaced the wide SF Pro Expanded headings and the rounded
/// taglines with one quiet voice, so Settings, pages, sheets, setup and separate windows all read the same. It ships
/// with macOS, so it costs nothing to download or load. Tight tracking can't live in a `Font`: inside a view, prefer
/// `.wispTitleFont(_:)` and `.wispDisplayFont(_:)`, which add it.
public extension Font {
    /// Big headings: the welcome title, the wordmark, page heroes.
    static func wispDisplay(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular)
    }

    /// Section headings: setup steps, Settings panes, sheets, empty states. A touch larger than asked, since the
    /// plain cut is narrower than the expanded one it replaced; medium under 18 pt so small headings stay firm.
    static func wispTitle(_ size: CGFloat) -> Font {
        .system(size: size * 1.1, weight: size < 18 ? .medium : .regular)
    }

    /// The friendly line under a heading.
    static func wispTagline(_ size: CGFloat) -> Font {
        .system(size: size, weight: .regular)
    }
}

public extension View {
    /// A big heading in Wisp's type, tightly tracked.
    func wispDisplayFont(_ size: CGFloat) -> some View {
        font(.wispDisplay(size)).tracking(-0.04 * size)
    }
}
