import Foundation

/// An assignment and when it's due.
public struct DueDateItem: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var title: String
    public var due: Date
    /// False when the page gave only a day (Wisp then uses 11:59 pm).
    public var hasTime: Bool
    /// The page it came from.
    public var url: URL?

    public var id: String { "\(title.lowercased())|\(Int(due.timeIntervalSinceReferenceDate))" }

    public init(title: String, due: Date, hasTime: Bool, url: URL? = nil) {
        self.title = title
        self.due = due
        self.hasTime = hasTime
        self.url = url
    }

    /// "in 3 days", "tomorrow", "in 5 hours", "today", "overdue".
    public func countdown(now: Date, calendar: Calendar = .current) -> String {
        let seconds = due.timeIntervalSince(now)
        if seconds < 0 { return "overdue" }
        if seconds < 3600 { return "in \(max(Int(seconds / 60), 1)) min" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: due)).day ?? 0
        if days == 0 { return seconds < 6 * 3600 ? "in \(Int(seconds / 3600)) h" : "today" }
        if days == 1 { return "tomorrow" }
        return "in \(days) days"
    }
}

/// Which pages may list due dates: learning sites (Canvas, Google Classroom, Moodle, Blackboard, Brightspace,
/// Schoology) and pages that call themselves a syllabus or course schedule.
public enum DueDatePages {
    private static let learningHosts = ["instructure.com", "canvas.", "classroom.google.com", "moodle", "blackboard.com",
                                        "brightspace.com", "d2l.", "schoology.com", "gradescope.com", "edstem.org"]

    public static func isCoursePage(url: URL?, title: String) -> Bool {
        guard let url, let host = url.host()?.lowercased() else { return false }
        if learningHosts.contains(where: { host.contains($0) }) { return true }
        let text = (title + " " + url.path()).lowercased()
        return ["syllabus", "course schedule", "class schedule", "assignments", "coursework", "homework"]
            .contains { text.contains($0) }
    }
}

/// Finds assignment due dates in a page's text, one line at a time.
///
/// Why line by line: learning sites put an assignment's name and its "Due Dec 5 at 11:59pm" on the same line or
/// the line above, and syllabi put a date and "Essay 2 due" on one line. Reading lines keeps the title next to its
/// date without understanding each site's layout.
public enum DueDateParser {
    public static func items(in text: String, url: URL? = nil, now: Date, calendar: Calendar = .current) -> [DueDateItem] {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(4000)
        var found: [DueDateItem] = []
        var seen = Set<String>()
        var previous: String?
        for line in lines {
            defer { previous = line }
            guard line.count <= 400, let item = item(from: line, previous: previous, url: url, now: now, calendar: calendar)
            else { continue }
            guard item.due > now.addingTimeInterval(-12 * 3600), item.due < now.addingTimeInterval(200 * 24 * 3600) else { continue }
            if seen.insert(item.id).inserted { found.append(item) }
        }
        return found.sorted { $0.due < $1.due }
    }

    private static let dueMarker = try! NSRegularExpression(
        pattern: #"\b(due|deadline|submit by|submission closes|closes|turn in by)\b:?"#, options: .caseInsensitive)
    private static let workWords = try! NSRegularExpression(
        pattern: #"\b(quiz|exam|midterm|final|essay|paper|project|homework|hw\s?\d*|problem set|pset|lab report|lab|assignment|presentation|report|response|draft|proposal|worksheet|test)\b"#,
        options: .caseInsensitive)
    private static let noDue = try! NSRegularExpression(pattern: #"\bno due date\b"#, options: .caseInsensitive)

    static func item(from line: String, previous: String?, url: URL?, now: Date, calendar: Calendar) -> DueDateItem? {
        let full = NSRange(line.startIndex..., in: line)
        guard noDue.firstMatch(in: line, range: full) == nil else { return nil }
        let marker = dueMarker.firstMatch(in: line, range: full)
        // A syllabus line without "due" counts when it names a kind of work ("Mar 3 – Midterm exam").
        guard marker != nil || workWords.firstMatch(in: line, range: full) != nil else { return nil }
        let searchFrom = marker.flatMap { Range($0.range, in: line)?.upperBound } ?? line.startIndex
        guard let expression = DateExpression.find(in: line, from: marker == nil ? line.startIndex : searchFrom,
                                                   now: now, calendar: calendar)
                ?? (marker != nil ? DateExpression.find(in: line, from: line.startIndex, now: now, calendar: calendar) : nil)
        else { return nil }
        var title = line
        // Cut away the date and the "due" phrase; what's left is the assignment's name.
        title.replaceSubrange(expression.range, with: " ")
        title = clean(title)
        if !isTitle(title), let previous, DateExpression.find(in: previous, from: previous.startIndex, now: now, calendar: calendar) == nil {
            title = clean(previous)
        }
        guard isTitle(title) else { return nil }
        return DueDateItem(title: title, due: expression.date, hasTime: expression.hasTime, url: url)
    }

    static func clean(_ text: String) -> String {
        var result = text.replacingOccurrences(of: #"\b(due|deadline|submit by|submission closes|closes|turn in by)\b:?"#,
                                               with: " ", options: [.regularExpression, .caseInsensitive])
        result = result.replacingOccurrences(of: #"\d+(\.\d+)?\s*(pts|points|pt)\b.*$"#, with: "",
                                             options: [.regularExpression, .caseInsensitive])
        let trim = CharacterSet.whitespaces.union(CharacterSet(charactersIn: "-–—|:•·,;()[]"))
        let connectors: Set<String> = ["at", "by", "on", "is", "are", "until", "before"]
        var words = result.split(whereSeparator: \.isWhitespace).map(String.init)
        // Only the edges lose their punctuation ("Essay 1: Personal narrative —" keeps its colon).
        func tidy() {
            words = words.filter { !$0.trimmingCharacters(in: trim).isEmpty }
            if let first = words.first { words[0] = first.trimmingCharacters(in: trim) }
            if let last = words.last { words[words.count - 1] = last.trimmingCharacters(in: trim) }
            words = words.filter { !$0.isEmpty }
        }
        tidy()
        while let last = words.last, connectors.contains(last.lowercased().trimmingCharacters(in: trim)) {
            words.removeLast()
            tidy()
        }
        while let first = words.first, connectors.contains(first.lowercased().trimmingCharacters(in: trim)) {
            words.removeFirst()
            tidy()
        }
        result = words.joined(separator: " ")
        return result.count > 90 ? String(result.prefix(90)) + "…" : result
    }

    private static func isTitle(_ text: String) -> Bool {
        let letters = text.filter(\.isLetter).count
        let generic: Set<String> = ["assignment", "assignments", "upcoming", "date", "time", "today", "tomorrow",
                                    "available until", "until", "closed", "submitted", "missing"]
        return letters >= 3 && !generic.contains(text.lowercased())
    }
}

/// A date (and maybe a time) written in a line of text.
struct DateExpression {
    let date: Date
    let hasTime: Bool
    let range: Range<String.Index>

    private static let month = #"(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)\.?"#
    private static let weekday = #"(?:(?:mon|tues?|wed(?:nes)?|thu(?:rs?)?|fri|sat(?:ur)?|sun)(?:day)?\.?,?\s+)?"#
    private static let time = #"(?:\s*(?:,|at|@|by)?\s*(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)|\s*(?:,|at|@|by)?\s*(\d{1,2}):(\d{2})(?!\s*[ap]\.?m)|\s*(?:at|by)?\s*(noon|midnight))?"#

    private static let patterns: [(NSRegularExpression, Kind)] = [
        (try! NSRegularExpression(pattern: weekday + month + #"\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?"# + time, options: .caseInsensitive), .monthDay),
        (try! NSRegularExpression(pattern: weekday + #"(\d{1,2})(?:st|nd|rd|th)?\s+(?:of\s+)?"# + month + #"(?:,?\s+(\d{4}))?"# + time, options: .caseInsensitive), .dayMonth),
        (try! NSRegularExpression(pattern: #"\b(\d{4})-(\d{2})-(\d{2})"# + time, options: .caseInsensitive), .iso),
        (try! NSRegularExpression(pattern: weekday + #"\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"# + time, options: .caseInsensitive), .numeric),
        (try! NSRegularExpression(pattern: #"\b(today|tonight|tomorrow|(?:(?:next|this)\s+)?(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b"# + time, options: .caseInsensitive), .relative),
    ]

    private enum Kind { case monthDay, dayMonth, iso, numeric, relative }

    static func find(in line: String, from start: String.Index, now: Date, calendar: Calendar) -> DateExpression? {
        let range = NSRange(start..<line.endIndex, in: line)
        var best: DateExpression?
        for (regex, kind) in patterns {
            guard let match = regex.firstMatch(in: line, range: range),
                  let found = make(match, kind: kind, in: line, now: now, calendar: calendar) else { continue }
            if best == nil || found.range.lowerBound < best!.range.lowerBound { best = found }
        }
        return best
    }

    private static func make(_ match: NSTextCheckingResult, kind: Kind, in line: String, now: Date,
                             calendar: Calendar) -> DateExpression? {
        func group(_ index: Int) -> String? {
            guard index < match.numberOfRanges, let range = Range(match.range(at: index), in: line) else { return nil }
            return String(line[range])
        }
        guard let whole = Range(match.range, in: line) else { return nil }
        var year: Int?, month: Int?, day: Int?
        let timeStart: Int
        switch kind {
        case .monthDay:
            month = group(1).flatMap(MonthName.number(of:))
            day = group(2).flatMap(Int.init)
            year = group(3).flatMap(Int.init)
            timeStart = 4
        case .dayMonth:
            day = group(1).flatMap(Int.init)
            month = group(2).flatMap(MonthName.number(of:))
            year = group(3).flatMap(Int.init)
            timeStart = 4
        case .iso:
            year = group(1).flatMap(Int.init)
            month = group(2).flatMap(Int.init)
            day = group(3).flatMap(Int.init)
            timeStart = 4
        case .numeric:
            let a = group(1).flatMap(Int.init) ?? 0, b = group(2).flatMap(Int.init) ?? 0
            // Month first (US), unless that can't be a month.
            (month, day) = a > 12 ? (b, a) : (a, b)
            year = group(3).flatMap(Int.init).map { $0 < 100 ? 2000 + $0 : $0 }
            timeStart = 4
        case .relative:
            timeStart = 2
        }
        let (hour, minute, hasTime) = time(group(timeStart), group(timeStart + 1), group(timeStart + 2),
                                           group(timeStart + 3), group(timeStart + 4), group(timeStart + 5))
        var dayStart: Date
        if kind == .relative {
            guard let word = group(1)?.lowercased(), let start = relativeDay(word, now: now, calendar: calendar) else { return nil }
            dayStart = start
        } else {
            guard let month, let day, (1...12).contains(month), (1...31).contains(day) else { return nil }
            let thisYear = calendar.component(.year, from: now)
            var parts = DateComponents(year: year ?? thisYear, month: month, day: day)
            guard let date = calendar.date(from: parts), calendar.component(.day, from: date) == day else { return nil }
            dayStart = date
            // No year given and the date is well past: it's next year's.
            if year == nil, date < now.addingTimeInterval(-45 * 24 * 3600) {
                parts.year = thisYear + 1
                dayStart = calendar.date(from: parts) ?? date
            }
        }
        guard let date = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: dayStart) else { return nil }
        return DateExpression(date: date, hasTime: hasTime, range: whole)
    }

    /// The hour and minute written, or 11:59 pm when none was (the usual end-of-day deadline).
    private static func time(_ hour12: String?, _ minute12: String?, _ meridiem: String?, _ hour24: String?,
                             _ minute24: String?, _ word: String?) -> (Int, Int, Bool) {
        if let word = word?.lowercased() {
            return word == "noon" ? (12, 0, true) : (23, 59, true)
        }
        if let hour12, var hour = Int(hour12), let meridiem = meridiem?.lowercased(), (1...12).contains(hour) {
            let pm = meridiem.hasPrefix("p")
            if hour == 12 { hour = pm ? 12 : 0 } else if pm { hour += 12 }
            let minute = minute12.flatMap(Int.init) ?? 0
            // "12:00 am" deadlines mean the end of the day before; keep them as written but in range.
            return (hour, min(minute, 59), true)
        }
        if let hour24, let hour = Int(hour24), let minute24, let minute = Int(minute24), hour < 24, minute < 60 {
            return (hour, minute, true)
        }
        return (23, 59, false)
    }

    private static func relativeDay(_ word: String, now: Date, calendar: Calendar) -> Date? {
        let today = calendar.startOfDay(for: now)
        switch word {
        case "today", "tonight": return today
        case "tomorrow": return calendar.date(byAdding: .day, value: 1, to: today)
        default:
            let names = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
            let isNext = word.hasPrefix("next ")
            guard let name = word.split(separator: " ").last, let target = names.firstIndex(of: String(name)) else { return nil }
            let current = calendar.component(.weekday, from: today) - 1
            var ahead = (target - current + 7) % 7
            if isNext, ahead == 0 { ahead = 7 }
            return calendar.date(byAdding: .day, value: ahead, to: today)
        }
    }
}

/// Due dates you added, for the sidebar's countdown. Past ones drop off a day after they were due.
public struct DueDateList: Codable, Equatable, Sendable {
    public private(set) var items: [DueDateItem] = []

    public init() {}

    public mutating func add(_ item: DueDateItem) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.append(item)
        items.sort { $0.due < $1.due }
    }

    public mutating func remove(_ id: String) { items.removeAll { $0.id == id } }

    public func contains(_ item: DueDateItem) -> Bool { items.contains { $0.id == item.id } }

    @discardableResult
    public mutating func prune(now: Date) -> Bool {
        let before = items.count
        items.removeAll { $0.due < now.addingTimeInterval(-24 * 3600) }
        return items.count != before
    }

    /// The next one due within two weeks, for the sidebar.
    public func next(now: Date) -> DueDateItem? {
        items.first { $0.due > now && $0.due < now.addingTimeInterval(14 * 24 * 3600) }
    }
}
