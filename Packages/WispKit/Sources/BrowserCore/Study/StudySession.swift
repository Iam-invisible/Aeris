import Foundation

/// How long a study session's work blocks and breaks are. 25/5 is the classic Pomodoro.
public struct StudyPlan: Codable, Equatable, Sendable {
    public var workMinutes: Int
    public var breakMinutes: Int

    public static let workChoices = [15, 20, 25, 30, 45, 50, 60, 90]
    public static let breakChoices = [3, 5, 10, 15, 20]

    public init(workMinutes: Int = 25, breakMinutes: Int = 5) {
        self.workMinutes = min(max(workMinutes, 1), 180)
        self.breakMinutes = min(max(breakMinutes, 1), 60)
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(workMinutes: (try? c.decodeIfPresent(Int.self, forKey: .workMinutes)) ?? 25,
                  breakMinutes: (try? c.decodeIfPresent(Int.self, forKey: .breakMinutes)) ?? 5)
    }

    private enum CodingKeys: String, CodingKey { case workMinutes, breakMinutes }

    public func length(of phase: StudyPhase) -> TimeInterval? {
        switch phase {
        case .work: TimeInterval(workMinutes * 60)
        case .rest: TimeInterval(breakMinutes * 60)
        case .ready: nil
        }
    }
}

/// Where a study session is: in a work block, on a break, or waiting for you to start the next block.
public enum StudyPhase: String, Codable, Sendable {
    case work
    case rest
    /// The break is over; nothing counts until you start the next block. A session left alone doesn't pile up
    /// study hours you didn't study.
    case ready
}

/// Something that happened as time passed, for the gentle notice.
public enum StudyEvent: Equatable, Sendable {
    /// A work block finished; `block` counts from 1.
    case workEnded(block: Int)
    case breakEnded
}

/// A running study session. Like `FocusSession`, it's dates rather than a timer, so it survives sleep and
/// relaunch and every question ("how long is left?") is a pure function of the time.
public struct StudySession: Codable, Equatable, Sendable {
    public private(set) var plan: StudyPlan
    public private(set) var phase: StudyPhase
    public private(set) var phaseStarted: Date
    /// Time left in the phase while paused; nil while running.
    public private(set) var pausedRemaining: TimeInterval?
    /// Work blocks finished in this session.
    public private(set) var completedBlocks: Int
    public let started: Date

    public init(plan: StudyPlan, start: Date) {
        self.plan = plan
        phase = .work
        phaseStarted = start
        pausedRemaining = nil
        completedBlocks = 0
        started = start
    }

    public var isPaused: Bool { pausedRemaining != nil }

    /// Whether Focus's blocking applies now: during a running work block.
    public var blocksDistractions: Bool { phase == .work && !isPaused }

    /// When the phase ends, or nil while paused or waiting.
    public var phaseEnds: Date? {
        guard !isPaused, let length = plan.length(of: phase) else { return nil }
        return phaseStarted.addingTimeInterval(length)
    }

    /// Time left in the phase at `date` (nil while waiting for the next block).
    public func remaining(at date: Date) -> TimeInterval? {
        if let pausedRemaining { return pausedRemaining }
        return phaseEnds.map { max(0, $0.timeIntervalSince(date)) }
    }

    /// How far through the phase it is, 0…1, for the ring.
    public func progress(at date: Date) -> Double {
        guard let length = plan.length(of: phase), length > 0, let remaining = remaining(at: date) else { return 0 }
        return min(1, max(0, 1 - remaining / length))
    }

    /// Moves past every phase that has ended by `date`: a finished work block becomes a break starting when the
    /// block ended, and a finished break waits for you. Returns what happened, and the study time to record.
    public mutating func advance(to date: Date) -> (events: [StudyEvent], studied: TimeInterval) {
        var events: [StudyEvent] = []
        var studied: TimeInterval = 0
        while let ends = phaseEnds, ends <= date {
            switch phase {
            case .work:
                studied += plan.length(of: .work) ?? 0
                completedBlocks += 1
                events.append(.workEnded(block: completedBlocks))
                phase = .rest
            case .rest:
                events.append(.breakEnded)
                phase = .ready
            case .ready:
                return (events, studied)
            }
            phaseStarted = ends
        }
        return (events, studied)
    }

    /// Starts the next work block now (from a break or while waiting).
    public mutating func startNextBlock(at date: Date) {
        phase = .work
        phaseStarted = date
        pausedRemaining = nil
    }

    /// Ends the phase early: a work block cut short counts only the time spent in it. Returns that time.
    public mutating func skip(at date: Date) -> TimeInterval {
        switch phase {
        case .work:
            let studied = studiedSoFar(at: date)
            completedBlocks += 1
            phase = .rest
            phaseStarted = date
            pausedRemaining = nil
            return studied
        case .rest, .ready:
            startNextBlock(at: date)
            return 0
        }
    }

    public mutating func pause(at date: Date) {
        guard !isPaused, let remaining = remaining(at: date) else { return }
        pausedRemaining = remaining
    }

    public mutating func resume(at date: Date) {
        guard let pausedRemaining, let length = plan.length(of: phase) else { return }
        phaseStarted = date.addingTimeInterval(pausedRemaining - length)
        self.pausedRemaining = nil
    }

    /// Study time in the current work block so far (0 on a break), for ending the session early.
    public func studiedSoFar(at date: Date) -> TimeInterval {
        guard phase == .work, let length = plan.length(of: .work), let remaining = remaining(at: date) else { return 0 }
        return max(0, length - remaining)
    }

    /// Changing the lengths applies from the next phase on, so a running block doesn't jump.
    public mutating func change(plan: StudyPlan) {
        self.plan = plan
    }

    /// The indicator's words: "Studying · 18:42", "Break · 4:10", "Paused · 12:00", "Ready for block 3".
    public func label(at date: Date) -> String {
        let time = remaining(at: date).map(FocusSession.countdownText) ?? ""
        if isPaused { return "Paused · \(time)" }
        switch phase {
        case .work: return "Studying · \(time)"
        case .rest: return "Break · \(time)"
        case .ready: return "Ready for block \(completedBlocks + 1)"
        }
    }

    /// The gentle notice's words for an event.
    public static func notice(for event: StudyEvent, plan: StudyPlan) -> (title: String, body: String) {
        switch event {
        case let .workEnded(block):
            let blocks = block == 1 ? "1 block" : "\(block) blocks"
            return ("Time for a break", "That's \(blocks) done. Stretch, get some water, and come back in \(plan.breakMinutes) minutes.")
        case .breakEnded:
            return ("Break's over", "Start the next block when you're ready.")
        }
    }
}

/// "School hours": the days and times daily site limits apply. Outside them, limited sites are free.
public struct SchoolHours: Codable, Equatable, Sendable {
    public var isOn: Bool
    /// `Calendar` weekdays: 1 is Sunday … 7 is Saturday.
    public var days: Set<Int>
    /// Minutes after midnight.
    public var start: Int
    public var end: Int

    public init(isOn: Bool = false, days: Set<Int> = [2, 3, 4, 5, 6], start: Int = 8 * 60, end: Int = 15 * 60) {
        self.isOn = isOn
        self.days = days.filter { (1...7).contains($0) }
        self.start = min(max(start, 0), 24 * 60 - 1)
        self.end = min(max(end, 0), 24 * 60)
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SchoolHours()
        self.init(isOn: (try? c.decodeIfPresent(Bool.self, forKey: .isOn)) ?? d.isOn,
                  days: (try? c.decodeIfPresent(Set<Int>.self, forKey: .days)) ?? d.days,
                  start: (try? c.decodeIfPresent(Int.self, forKey: .start)) ?? d.start,
                  end: (try? c.decodeIfPresent(Int.self, forKey: .end)) ?? d.end)
    }

    private enum CodingKeys: String, CodingKey { case isOn, days, start, end }

    /// Whether `date` falls in school hours. Hours that cross midnight (22:00–02:00) belong to the day they start.
    public func contains(_ date: Date, calendar: Calendar = .current) -> Bool {
        let parts = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        guard let weekday = parts.weekday else { return false }
        let minute = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
        if start < end { return days.contains(weekday) && minute >= start && minute < end }
        if start == end { return false }
        let yesterday = weekday == 1 ? 7 : weekday - 1
        return (days.contains(weekday) && minute >= start) || (days.contains(yesterday) && minute < end)
    }

    /// Whether daily site limits apply at `date`: always without a schedule, only in school hours with one.
    public func limitsApply(at date: Date, calendar: Calendar = .current) -> Bool {
        !isOn || contains(date, calendar: calendar)
    }

    /// "Weekdays, 8:00 AM–3:00 PM", "Mon, Wed, Fri, 9:00 AM–12:00 PM".
    public func summary(calendar: Calendar = .current, locale: Locale = .current) -> String {
        let dayText: String
        switch days {
        case [2, 3, 4, 5, 6]: dayText = "Weekdays"
        case Set(1...7): dayText = "Every day"
        case [1, 7]: dayText = "Weekends"
        case []: return "No days picked"
        default:
            var symbols = calendar.shortWeekdaySymbols
            if symbols.count != 7 { symbols = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"] }
            // In the calendar's own week order (Monday first in most places).
            let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
            // Runs of three or more days read as a range: "Mon–Sat", "Mon, Tue", "Mon–Wed, Fri".
            var runs: [[Int]] = []
            for day in order where days.contains(day) {
                if let last = runs.last?.last, order.firstIndex(of: last).map({ order[$0 + 1 < 7 ? $0 + 1 : $0] }) == day {
                    runs[runs.count - 1].append(day)
                } else {
                    runs.append([day])
                }
            }
            dayText = runs.map { run in
                run.count >= 3 ? "\(symbols[run[0] - 1])–\(symbols[run[run.count - 1] - 1])" : run.map { symbols[$0 - 1] }.joined(separator: ", ")
            }.joined(separator: ", ")
        }
        return "\(dayText), \(Self.timeText(start, locale: locale))–\(Self.timeText(end, locale: locale))"
    }

    /// "8:00 AM" (or "08:00", following the locale) for minutes after midnight.
    public static func timeText(_ minutes: Int, locale: Locale = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let date = calendar.date(from: DateComponents(year: 2001, month: 1, day: 1, hour: minutes / 60, minute: minutes % 60)) ?? Date()
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar)
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }
}

/// Study hours per day, for the weekly summary. Only daily totals are kept (no sites, no pages), for 12 weeks.
public struct StudyLog: Codable, Equatable, Sendable {
    /// Seconds studied per day (`DayKey`).
    public private(set) var days: [String: Double]

    public static let keptDays = 84

    public init(days: [String: Double] = [:]) {
        self.days = days
    }

    public mutating func record(_ seconds: TimeInterval, at date: Date, calendar: Calendar = .current) {
        guard seconds > 0, seconds.isFinite else { return }
        days[DayKey.key(for: date, calendar: calendar), default: 0] += seconds
        // Keys sort by date ("2027-01-15"), so older days drop off without touching newer ones.
        guard let oldest = calendar.date(byAdding: .day, value: -(Self.keptDays - 1), to: date) else { return }
        let cutoff = DayKey.key(for: oldest, calendar: calendar)
        days = days.filter { $0.key >= cutoff }
    }

    public func seconds(on date: Date, calendar: Calendar = .current) -> TimeInterval {
        days[DayKey.key(for: date, calendar: calendar)] ?? 0
    }

    /// The week containing `date` (in the calendar's own week, Monday first in most places).
    public func week(containing date: Date, calendar: Calendar = .current) -> StudyWeek {
        let start = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? calendar.startOfDay(for: date)
        let dates = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        let previousStart = calendar.date(byAdding: .day, value: -7, to: start) ?? start
        let previous = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: previousStart) }
            .reduce(0) { $0 + seconds(on: $1, calendar: calendar) }
        let today = calendar.startOfDay(for: date)
        return StudyWeek(days: dates.map { StudyDay(date: $0, seconds: seconds(on: $0, calendar: calendar),
                                                    isFuture: calendar.startOfDay(for: $0) > today) },
                         previousTotal: previous, streak: streak(endingAt: date, calendar: calendar))
    }

    /// Days in a row with some study, up to `date` (today not counting against it until it's over).
    public func streak(endingAt date: Date, calendar: Calendar = .current) -> Int {
        var count = 0
        var day = date
        if seconds(on: day, calendar: calendar) == 0 {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: day) else { return 0 }
            day = yesterday
        }
        while seconds(on: day, calendar: calendar) > 0, count < Self.keptDays {
            count += 1
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { break }
            day = previous
        }
        return count
    }
}

public struct StudyDay: Equatable, Sendable, Identifiable {
    public var date: Date
    public var seconds: TimeInterval
    public var isFuture: Bool
    public var id: Date { date }
}

/// One week of study, for Settings and the study card.
public struct StudyWeek: Equatable, Sendable {
    public var days: [StudyDay]
    public var previousTotal: TimeInterval
    /// Days in a row with some study.
    public var streak: Int

    public var total: TimeInterval { days.reduce(0) { $0 + $1.seconds } }
    public var best: StudyDay? { days.filter { $0.seconds > 0 }.max { $0.seconds < $1.seconds } }

    /// "3 h 20 min this week, 40 min more than last week."
    public var summary: String {
        guard total > 0 else { return previousTotal > 0 ? "No study yet this week. Last week: \(StudyDuration.text(previousTotal))." : "No study sessions yet this week." }
        var text = "\(StudyDuration.text(total)) this week"
        let difference = total - previousTotal
        if previousTotal > 0, abs(difference) >= 60 {
            text += difference > 0 ? ", \(StudyDuration.text(difference)) more than last week"
                : ", \(StudyDuration.text(-difference)) less than last week"
        }
        return text + "."
    }
}

/// Study time as people say it: "45 min", "2 h", "3 h 20 min".
public enum StudyDuration {
    public static func text(_ seconds: TimeInterval) -> String {
        let minutes = Int((max(0, seconds) / 60).rounded())
        if minutes < 60 { return "\(minutes) min" }
        let hours = minutes / 60, rest = minutes % 60
        return rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
    }
}

/// The study features' settings, kept together in `BrowserSettings.study`.
public struct StudySettings: Codable, Equatable, Sendable {
    public var plan = StudyPlan()
    /// Focus's distracting sites are blocked during work blocks.
    public var blocksSitesWhileStudying = true
    /// A notification when a block or break ends (only shown when Wisp isn't in front; the indicator says it too).
    public var notifiesAtEnd = true
    public var schoolHours = SchoolHours()
    /// The playback speed last picked per site (host without "www."), for Lecture mode. 1× isn't kept.
    public var playbackSpeeds: [String: Double] = [:]

    public init() {}

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = StudySettings()
        plan = (try? c.decodeIfPresent(StudyPlan.self, forKey: .plan)) ?? d.plan
        blocksSitesWhileStudying = (try? c.decodeIfPresent(Bool.self, forKey: .blocksSitesWhileStudying)) ?? d.blocksSitesWhileStudying
        notifiesAtEnd = (try? c.decodeIfPresent(Bool.self, forKey: .notifiesAtEnd)) ?? d.notifiesAtEnd
        schoolHours = (try? c.decodeIfPresent(SchoolHours.self, forKey: .schoolHours)) ?? d.schoolHours
        playbackSpeeds = (try? c.decodeIfPresent([String: Double].self, forKey: .playbackSpeeds)) ?? d.playbackSpeeds
    }

    private enum CodingKeys: String, CodingKey { case plan, blocksSitesWhileStudying, notifiesAtEnd, schoolHours, playbackSpeeds }
}
