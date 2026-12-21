import Foundation

/// The bangs Wisp knows out of the box, plus lookup that merges in the user's own.
/// Built-ins live in code (not a downloaded list) so bangs work offline and never contact a bang service;
/// the list is short on purpose: the sites people actually search every day.
public enum BangCatalog {
    public static let builtIn: [Bang] = [
        // Search engines
        Bang(trigger: "g", name: "Google", template: "https://www.google.com/search?q=%s"),
        Bang(trigger: "ddg", name: "DuckDuckGo", template: "https://duckduckgo.com/?q=%s"),
        Bang(trigger: "b", name: "Bing", template: "https://www.bing.com/search?q=%s"),
        Bang(trigger: "k", name: "Kagi", template: "https://kagi.com/search?q=%s"),
        Bang(trigger: "brave", name: "Brave Search", template: "https://search.brave.com/search?q=%s"),
        Bang(trigger: "eco", name: "Ecosia", template: "https://www.ecosia.org/search?q=%s"),
        Bang(trigger: "sp", name: "Startpage", template: "https://www.startpage.com/do/search?q=%s"),
        Bang(trigger: "gi", name: "Google Images", template: "https://www.google.com/search?tbm=isch&q=%s"),
        Bang(trigger: "gn", name: "Google News", template: "https://news.google.com/search?q=%s"),
        Bang(trigger: "scholar", name: "Google Scholar", template: "https://scholar.google.com/scholar?q=%s"),
        Bang(trigger: "pplx", name: "Perplexity", template: "https://www.perplexity.ai/search?q=%s"),

        // Reference
        Bang(trigger: "w", name: "Wikipedia", template: "https://en.wikipedia.org/wiki/Special:Search?search=%s"),
        Bang(trigger: "wiki", name: "Wikipedia", template: "https://en.wikipedia.org/wiki/Special:Search?search=%s"),
        Bang(trigger: "wt", name: "Wiktionary", template: "https://en.wiktionary.org/wiki/Special:Search?search=%s"),
        Bang(trigger: "d", name: "Merriam-Webster", template: "https://www.merriam-webster.com/dictionary/%s"),
        Bang(trigger: "th", name: "Merriam-Webster Thesaurus", template: "https://www.merriam-webster.com/thesaurus/%s"),
        Bang(trigger: "ud", name: "Urban Dictionary", template: "https://www.urbandictionary.com/define.php?term=%s"),
        Bang(trigger: "wa", name: "Wolfram Alpha", template: "https://www.wolframalpha.com/input?i=%s"),
        Bang(trigger: "gt", name: "Google Translate",
             template: "https://translate.google.com/?sl=auto&tl=en&text=%s&op=translate"),
        Bang(trigger: "translate", name: "Google Translate",
             template: "https://translate.google.com/?sl=auto&tl=en&text=%s&op=translate"),
        Bang(trigger: "arxiv", name: "arXiv", template: "https://arxiv.org/search/?query=%s&searchtype=all"),

        // Maps
        Bang(trigger: "m", name: "Google Maps", template: "https://www.google.com/maps/search/?api=1&query=%s"),
        Bang(trigger: "maps", name: "Google Maps", template: "https://www.google.com/maps/search/?api=1&query=%s"),
        Bang(trigger: "am", name: "Apple Maps", template: "https://maps.apple.com/?q=%s"),
        Bang(trigger: "osm", name: "OpenStreetMap", template: "https://www.openstreetmap.org/search?query=%s"),
        Bang(trigger: "yelp", name: "Yelp", template: "https://www.yelp.com/search?find_desc=%s"),

        // Developers
        Bang(trigger: "gh", name: "GitHub", template: "https://github.com/search?q=%s"),
        Bang(trigger: "gl", name: "GitLab", template: "https://gitlab.com/search?search=%s"),
        Bang(trigger: "so", name: "Stack Overflow", template: "https://stackoverflow.com/search?q=%s"),
        Bang(trigger: "mdn", name: "MDN Web Docs", template: "https://developer.mozilla.org/en-US/search?q=%s"),
        Bang(trigger: "caniuse", name: "Can I use", template: "https://caniuse.com/?search=%s"),
        Bang(trigger: "apple", name: "Apple Developer", template: "https://developer.apple.com/search/?q=%s"),
        Bang(trigger: "swift", name: "Apple Developer", template: "https://developer.apple.com/search/?q=%s"),
        Bang(trigger: "npm", name: "npm", template: "https://www.npmjs.com/search?q=%s"),
        Bang(trigger: "pypi", name: "PyPI", template: "https://pypi.org/search/?q=%s"),
        Bang(trigger: "py", name: "Python docs", template: "https://docs.python.org/3/search.html?q=%s"),
        Bang(trigger: "crates", name: "crates.io", template: "https://crates.io/search?q=%s"),
        Bang(trigger: "rust", name: "Rust docs", template: "https://doc.rust-lang.org/std/?search=%s"),
        Bang(trigger: "go", name: "Go packages", template: "https://pkg.go.dev/search?q=%s"),
        Bang(trigger: "rb", name: "RubyGems", template: "https://rubygems.org/search?query=%s"),
        Bang(trigger: "dh", name: "Docker Hub", template: "https://hub.docker.com/search?q=%s"),
        Bang(trigger: "hf", name: "Hugging Face", template: "https://huggingface.co/models?search=%s"),
        Bang(trigger: "hn", name: "Hacker News", template: "https://hn.algolia.com/?q=%s"),

        // Video, music and books
        Bang(trigger: "yt", name: "YouTube", template: "https://www.youtube.com/results?search_query=%s"),
        Bang(trigger: "ytm", name: "YouTube Music", template: "https://music.youtube.com/search?q=%s"),
        Bang(trigger: "imdb", name: "IMDb", template: "https://www.imdb.com/find/?q=%s"),
        Bang(trigger: "tmdb", name: "TMDB", template: "https://www.themoviedb.org/search?query=%s"),
        Bang(trigger: "twitch", name: "Twitch", template: "https://www.twitch.tv/search?term=%s"),
        Bang(trigger: "spotify", name: "Spotify", template: "https://open.spotify.com/search/%s"),
        Bang(trigger: "sc", name: "SoundCloud", template: "https://soundcloud.com/search?q=%s"),
        Bang(trigger: "bc", name: "Bandcamp", template: "https://bandcamp.com/search?q=%s"),
        Bang(trigger: "genius", name: "Genius", template: "https://genius.com/search?q=%s"),
        Bang(trigger: "gr", name: "Goodreads", template: "https://www.goodreads.com/search?q=%s"),
        Bang(trigger: "steam", name: "Steam", template: "https://store.steampowered.com/search/?term=%s"),

        // Social and news
        Bang(trigger: "r", name: "Reddit", template: "https://www.reddit.com/search/?q=%s"),
        Bang(trigger: "x", name: "X", template: "https://x.com/search?q=%s"),
        Bang(trigger: "tw", name: "X", template: "https://x.com/search?q=%s"),
        Bang(trigger: "bsky", name: "Bluesky", template: "https://bsky.app/search?q=%s"),
        Bang(trigger: "fb", name: "Facebook", template: "https://www.facebook.com/search/top/?q=%s"),
        Bang(trigger: "li", name: "LinkedIn", template: "https://www.linkedin.com/search/results/all/?keywords=%s"),
        Bang(trigger: "pin", name: "Pinterest", template: "https://www.pinterest.com/search/pins/?q=%s"),
        Bang(trigger: "q", name: "Quora", template: "https://www.quora.com/search?q=%s"),
        Bang(trigger: "med", name: "Medium", template: "https://medium.com/search?q=%s"),
        Bang(trigger: "nyt", name: "The New York Times", template: "https://www.nytimes.com/search?query=%s"),
        Bang(trigger: "bbc", name: "BBC", template: "https://www.bbc.co.uk/search?q=%s"),

        // Shopping
        Bang(trigger: "a", name: "Amazon", template: "https://www.amazon.com/s?k=%s"),
        Bang(trigger: "ebay", name: "eBay", template: "https://www.ebay.com/sch/i.html?_nkw=%s"),
        Bang(trigger: "etsy", name: "Etsy", template: "https://www.etsy.com/search?q=%s"),
        Bang(trigger: "walmart", name: "Walmart", template: "https://www.walmart.com/search?q=%s"),
        Bang(trigger: "bb", name: "Best Buy", template: "https://www.bestbuy.com/site/searchpage.jsp?st=%s"),

        // Google apps
        Bang(trigger: "gd", name: "Google Drive", template: "https://drive.google.com/drive/search?q=%s"),
    ]

    private static let builtInByTrigger: [String: Bang] = {
        var map: [String: Bang] = [:]
        for bang in builtIn where map[bang.trigger] == nil { map[bang.trigger] = bang }
        return map
    }()

    /// The bang for `trigger` (with or without "!", any case). A valid custom bang wins over a built-in one.
    public static func bang(for trigger: String, custom: [Bang]) -> Bang? {
        let key = Bang(trigger: trigger, name: "", template: "").trigger
        guard !key.isEmpty else { return nil }
        if let mine = custom.first(where: { $0.trigger == key && $0.isValid }) { return mine }
        return builtInByTrigger[key]
    }

    /// Every usable bang: the user's valid ones first, then built-ins they haven't overridden,
    /// each group sorted by trigger.
    public static func all(custom: [Bang]) -> [Bang] {
        var seen = Set<String>()
        var mine: [Bang] = []
        for bang in custom where bang.isValid && seen.insert(bang.trigger).inserted { mine.append(bang) }
        let rest = builtIn.filter { seen.insert($0.trigger).inserted }
        return mine.sorted { $0.trigger < $1.trigger } + rest.sorted { $0.trigger < $1.trigger }
    }
}
