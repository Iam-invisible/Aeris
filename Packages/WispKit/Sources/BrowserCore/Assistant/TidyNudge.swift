import Foundation

/// When to offer Tidy Tabs on its own: once a Space passes `threshold` regular tabs, then again only after
/// `step` more, so dismissing it isn't followed by a prompt on every new tab.
public enum TidyNudge {
    public static let threshold = 15
    public static let step = 10

    /// - Parameter lastOffered: the tab count when it was last offered in this Space, if ever.
    public static func shouldOffer(tabCount: Int, lastOffered: Int?) -> Bool {
        guard tabCount >= threshold else { return false }
        guard let lastOffered else { return true }
        return tabCount >= lastOffered + step
    }

    /// What to remember after the tab count changes: forget the offer once the Space is back under the
    /// threshold, so tidying up and refilling it offers again.
    public static func remembered(_ lastOffered: Int?, tabCount: Int) -> Int? {
        tabCount < threshold ? nil : lastOffered
    }
}
