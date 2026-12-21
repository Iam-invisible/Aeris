import Foundation

/// Convert relative dates in a description to a local, half-open range over the last visit Wisp actually stores.
public struct HistoryRecall: Sendable {
    public let interval: DateInterval?
    public let terms: [String]

    public init(_ description: String, now: Date = .now, calendar: Calendar = .current) {
        var words = description.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let today = calendar.startOfDay(for: now)
        var range: DateInterval?
        func remove(_ phrase: String) -> Bool {
            let pieces = phrase.split(separator: " ").map(String.init)
            guard let i = words.indices.first(where: { words[$0...].starts(with: pieces) }) else { return false }
            words.removeSubrange(i..<(i + pieces.count))
            return true
        }
        if remove("yesterday"), let start = calendar.date(byAdding: .day, value: -1, to: today) {
            range = DateInterval(start: start, end: today)
        } else if remove("today") {
            range = calendar.dateInterval(of: .day, for: today)
        } else {
            for (i, day) in ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].enumerated() {
                let last = remove("last " + day)
                guard last || remove("on " + day) || remove(day) else { continue }
                let days = (calendar.component(.weekday, from: today) - i - 1 + 7) % 7
                if let start = calendar.date(byAdding: .day, value: -(days == 0 && last ? 7 : days), to: today) {
                    range = calendar.dateInterval(of: .day, for: start)
                }
                break
            }
            if range == nil {
                for (unit, label) in [(Calendar.Component.weekOfYear, "week"), (.month, "month")] {
                    let last = remove("last " + label)
                    guard last || remove("this " + label) else { continue }
                    if let start = calendar.date(byAdding: unit, value: last ? -1 : 0, to: today) {
                        range = calendar.dateInterval(of: unit, for: start)
                    }
                    break
                }
            }
        }
        interval = range
        let ignored = Set("find search show me my history for where when was were what which did i we see saw visit visited read look looking at on in that the a an and or to of about from with it had has is website site page article opened open please can you remember".split(separator: " ").map(String.init))
        terms = Array(words.filter { !ignored.contains($0) && $0.count > 1 }.prefix(8))
    }
}
