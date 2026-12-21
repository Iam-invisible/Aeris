import Foundation

/// A page "Clean your soul" puts in history: something nobody would mind you having read.
public struct WholesomePage: Equatable, Hashable, Sendable {
    public let url: URL
    public let title: String

    init(_ address: String, _ title: String) {
        url = URL(string: address)!
        self.title = title
    }
}

/// "Clean your soul": history that's been cleared (or the sites you'd rather not see in it) is filled back in with
/// wholesome pages at the same times, so your history looks lived in rather than wiped. Like Opera GX's "Fake My
/// History".
///
/// Why the same times: an empty afternoon in history is a tell. Keeping each removed visit's time keeps the shape of
/// your day; only what you read changes. Pure: the list and the shuffle are here, the database writes in the Shell.
public enum WholesomeHistory {
    /// The most pages one clean adds back, so clearing years of history doesn't write thousands of rows.
    public static let maximumVisits = 400

    /// Study and curiosity: encyclopedias, courses, science and classics. Addresses that have been stable for
    /// years, so they open to the page their title says.
    public static let pages: [WholesomePage] = [
        WholesomePage("https://en.wikipedia.org/wiki/Photosynthesis", "Photosynthesis - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Pythagorean_theorem", "Pythagorean theorem - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Mitochondrion", "Mitochondrion - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Industrial_Revolution", "Industrial Revolution - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Black_hole", "Black hole - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Periodic_table", "Periodic table - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Shakespeare%27s_sonnets", "Shakespeare's sonnets - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Supply_and_demand", "Supply and demand - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Plate_tectonics", "Plate tectonics - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Renaissance", "Renaissance - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/DNA", "DNA - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Calculus", "Calculus - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Water_cycle", "Water cycle - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Ancient_Rome", "Ancient Rome - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Ada_Lovelace", "Ada Lovelace - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Marie_Curie", "Marie Curie - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Honey_bee", "Honey bee - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Origami", "Origami - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Volunteering", "Volunteering - Wikipedia"),
        WholesomePage("https://en.wikipedia.org/wiki/Meditation", "Meditation - Wikipedia"),
        WholesomePage("https://www.khanacademy.org/math/algebra", "Algebra 1 | Math | Khan Academy"),
        WholesomePage("https://www.khanacademy.org/science/biology", "Biology library | Science | Khan Academy"),
        WholesomePage("https://www.khanacademy.org/computing/computer-programming",
                      "Computer programming | Computing | Khan Academy"),
        WholesomePage("https://www.khanacademy.org/humanities/world-history", "World history | Khan Academy"),
        WholesomePage("https://apod.nasa.gov/apod/astropix.html", "Astronomy Picture of the Day"),
        WholesomePage("https://science.nasa.gov/solar-system/", "Our Solar System - NASA Science"),
        WholesomePage("https://www.gutenberg.org/ebooks/1342", "Pride and Prejudice by Jane Austen | Project Gutenberg"),
        WholesomePage("https://www.gutenberg.org/ebooks/84", "Frankenstein by Mary Wollstonecraft Shelley | Project Gutenberg"),
        WholesomePage("https://www.gutenberg.org/ebooks/1513", "Romeo and Juliet by William Shakespeare | Project Gutenberg"),
        WholesomePage("https://ocw.mit.edu/", "MIT OpenCourseWare | Free Online Course Materials"),
        WholesomePage("https://www.britannica.com/science/photosynthesis", "Photosynthesis | Britannica"),
        WholesomePage("https://www.britannica.com/event/French-Revolution", "French Revolution | Britannica"),
        WholesomePage("https://www.nationalgeographic.com/animals", "Animals | National Geographic"),
        WholesomePage("https://www.si.edu/", "Smithsonian Institution"),
        WholesomePage("https://www.duolingo.com/learn", "Duolingo - The world's best way to learn a language"),
        WholesomePage("https://www.bbc.co.uk/bitesize", "BBC Bitesize"),
        WholesomePage("https://www.desmos.com/calculator", "Desmos | Graphing Calculator"),
        WholesomePage("https://www.wolframalpha.com/", "Wolfram|Alpha: Computational Intelligence"),
        WholesomePage("https://www.coursera.org/", "Coursera | Degrees, Certificates, & Free Online Courses"),
        WholesomePage("https://www.ted.com/talks", "TED: Ideas change everything"),
    ]

    /// One wholesome visit for each of `times` (newest first, at most `maximumVisits`), with pages in a shuffled
    /// order so neighbours differ. `seed` makes the order repeatable (tests); pass nothing for a new order each time.
    public static func replacements(for times: [Date], seed: UInt64 = .random(in: 1...UInt64.max))
        -> [(page: WholesomePage, date: Date)] {
        let kept = times.sorted(by: >).prefix(maximumVisits)
        guard !kept.isEmpty else { return [] }
        var generator = SeededGenerator(seed: seed)
        var order: [WholesomePage] = []
        return kept.map { date in
            if order.isEmpty { order = pages.shuffled(using: &generator) }
            return (order.removeLast(), date)
        }
    }
}

/// A small repeatable random generator (SplitMix64), so a seed always gives the same shuffle.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
