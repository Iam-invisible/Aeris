import Foundation

/// Checks that a step is something the request asked for. The on-device model is small and sometimes adds a
/// step nobody asked for ("switch to a tab" before clicking, or a search for a word in the request); a step
/// is kept only when the request uses a word for that kind of action. Plain word lists, no model call.
public enum ActionGrounding {
    public enum Kind: Sendable {
        case show, close, pin, mute, sideBySide, move, switchSpace, open, back, forward, reload, reader
    }

    static let words: [Kind: [String]] = [
        .show: ["switch", "show", "go to", "open", "take me", "bring", "jump", "focus", "select", "find", "back to"],
        .close: ["close", "kill", "get rid", "remove", "clean", "clear", "archive", "shut", "dismiss", "drop"],
        .pin: ["pin"],
        .mute: ["mute", "silence", "quiet", "sound", "audio", "shut up", "hush"],
        .sideBySide: ["side by side", "side-by-side", "split", "next to", "beside", "together", "compare"],
        .move: ["move", "put", "send", "drag", "transfer", "space"],
        .switchSpace: ["space", "switch", "go to", "go there", "take me", "follow"],
        .open: ["open", "go to", "go on", "visit", "search", "look up", "google", "find", "navigate", "load", "take me",
                "new tab", "play", "listen", "watch"],
        .back: ["back", "previous"],
        .forward: ["forward", "next page"],
        .reload: ["reload", "refresh"],
        .reader: ["reader", "read", "clean", "clutter"],
    ]

    /// True when the request mentions this kind of action, or there's no request to check against.
    public static func allows(_ kind: Kind, request: String) -> Bool {
        let text = " " + request.lowercased() + " "
        guard !request.trimmingCharacters(in: .whitespaces).isEmpty else { return true }
        return (words[kind] ?? []).contains { text.contains($0) }
    }

    /// The request means the tabs picked in the sidebar ("move these tabs", "close the selected tabs").
    public static func mentionsPickedTabs(_ request: String) -> Bool {
        let text = " " + PageControlMatcher.normalized(request) + " "
        return [" these ", " those ", " picked ", " selected tabs "].contains { text.contains($0) }
    }

    /// The request means the current tab ("pin this", "close it"), so a site it also names isn't the only target.
    public static func mentionsCurrentTab(_ request: String) -> Bool {
        let words = Set(PageControlMatcher.normalized(request).split(separator: " ").map(String.init))
        return !words.isDisjoint(with: ["this", "it", "current", "here", "selected"])
    }

    /// The tabs of the sites the request names by name ("my YouTube tabs" → youtube.com, about.youtube.com),
    /// and how many different sites it names. Only a site's own name counts, not words like "about" in an
    /// address, so "the tab about cats" names no site.
    /// `everyTab` is true when the request means all of them ("my YouTube tabs", "all YouTube", "every GitHub page").
    public static func namedSiteTabs(_ request: String, in tabs: [ActionContext.Tab])
        -> (tabs: [ActionContext.Tab], sites: Int, everyTab: Bool) {
        let text = PageControlMatcher.normalized(request)
        let words = Set(text.split(separator: " ").map(String.init))
        var sites = Set<String>()
        let named = tabs.filter { tab in
            guard let site = TabSelector.siteName(of: tab.host) else { return false }
            if words.contains(site) {
                sites.insert(site)
                return true
            }
            for (alias, hosts) in TabSelector.siteAliases where words.contains(alias)
                && hosts.contains(where: { tab.host == $0 || tab.host.hasSuffix("." + $0) }) {
                sites.insert(alias)
                return true
            }
            return false
        }
        let plural = sites.contains { site in
            [" tabs", " pages", " ones"].contains { (" " + text + " ").contains(" \(site)\($0) ") }
        }
        let everyTab = plural || !words.isDisjoint(with: ["all", "every", "each"])
        return (named, sites.count, everyTab)
    }

    /// The request says how many ("my last two tabs", "the 3 most recent"). Without that the model's count is
    /// ignored: it often passes 1 for "my YouTube tabs".
    public static func mentionsCount(_ request: String) -> Bool {
        let words = Set(PageControlMatcher.normalized(request).split(separator: " ").map(String.init))
        let counting: Set<String> = ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                                     "both", "couple", "few", "last", "latest", "recent", "newest", "first", "oldest"]
        return !words.isDisjoint(with: counting) || mentionsNumbers(request)
    }

    /// The request names tabs by number ("tab 3", "tabs 2 and 5"), so the model's numbers can be trusted over
    /// the site words it also gave.
    public static func mentionsNumbers(_ request: String) -> Bool {
        request.contains(where: \.isNumber)
    }
}
