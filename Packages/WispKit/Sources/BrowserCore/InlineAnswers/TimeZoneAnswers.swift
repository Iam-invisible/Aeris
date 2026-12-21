import Foundation

/// "5pm PST in London", "noon in Tokyo", "3:30 pm est to ist", "time in Sydney".
enum TimeZoneAnswers {
    static func answer(for text: String, now: Date, here: TimeZone, locale: Locale) -> InlineAnswer? {
        let lower = text.lowercased()
        // "time in tokyo" / "what time is it in tokyo"
        for lead in ["what time is it in ", "time in ", "current time in "] where lower.hasPrefix(lead) {
            guard let zone = zone(named: String(lower.dropFirst(lead.count))) else { return nil }
            let place = placeName(String(text.dropFirst(lead.count)), zone: zone)
            let result = clock(now, in: zone, locale: locale)
            return InlineAnswer(kind: .time, result: "\(result) in \(place)",
                                detail: dayNote(now, from: here, to: zone, locale: locale) ?? zoneNote(zone, at: now),
                                copyText: result)
        }
        guard let (left, right) = InlineAnswers.split(text), let target = zone(named: right.lowercased()) else { return nil }
        // Left side: a time, then optionally a zone ("5pm pst", "17:30 london", "noon").
        guard let (hour, minute, rest) = clockTime(left.lowercased()) else { return nil }
        let source = rest.isEmpty ? here : zone(named: rest)
        guard let source else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = source
        guard let moment = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: now) else { return nil }
        let result = clock(moment, in: target, locale: locale)
        let place = placeName(right, zone: target)
        let from = clock(moment, in: source, locale: locale)
        let sourceName = rest.isEmpty ? "here" : placeName(rest, zone: source)
        var detail = "\(from) \(sourceName)"
        if let note = dayNote(moment, from: source, to: target, locale: locale) { detail += " · \(note)" }
        return InlineAnswer(kind: .time, result: "\(result) in \(place)", detail: detail, copyText: result)
    }

    /// "5pm", "5 pm", "5:30pm", "17:30", "noon", "midnight", followed by anything (the zone).
    static func clockTime(_ text: String) -> (Int, Int, String)? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("noon") { return (12, 0, trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces)) }
        if trimmed.hasPrefix("midnight") { return (0, 0, trimmed.dropFirst(8).trimmingCharacters(in: .whitespaces)) }
        let pattern = #"^(\d{1,2})(?::(\d{2}))?\s*(am|pm|a\.m\.|p\.m\.)?\s*(.*)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) else { return nil }
        func group(_ i: Int) -> String? { Range(match.range(at: i), in: trimmed).map { String(trimmed[$0]) } }
        guard var hour = group(1).flatMap(Int.init) else { return nil }
        let minute = group(2).flatMap(Int.init) ?? 0
        let meridiem = group(3)
        // A bare number needs am/pm or minutes, so "5 in london" (5 what?) isn't a time.
        guard meridiem != nil || group(2) != nil, minute < 60 else { return nil }
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            let pm = meridiem.hasPrefix("p")
            if hour == 12 { hour = pm ? 12 : 0 } else if pm { hour += 12 }
        }
        guard hour < 24 else { return nil }
        return (hour, minute, group(4)?.trimmingCharacters(in: .whitespaces) ?? "")
    }

    /// Abbreviations people type. Ones that mean several zones (IST, CST) take the most common meaning.
    static let abbreviations: [String: String] = [
        "pst": "America/Los_Angeles", "pdt": "America/Los_Angeles", "pt": "America/Los_Angeles", "pacific": "America/Los_Angeles",
        "mst": "America/Denver", "mdt": "America/Denver", "mt": "America/Denver", "mountain": "America/Denver",
        "cst": "America/Chicago", "cdt": "America/Chicago", "ct": "America/Chicago", "central": "America/Chicago",
        "est": "America/New_York", "edt": "America/New_York", "et": "America/New_York", "eastern": "America/New_York",
        "akst": "America/Anchorage", "hst": "Pacific/Honolulu", "ast": "America/Halifax",
        "gmt": "GMT", "utc": "UTC", "z": "UTC", "bst": "Europe/London", "uk": "Europe/London", "wet": "Europe/Lisbon",
        "cet": "Europe/Paris", "cest": "Europe/Paris", "eet": "Europe/Athens", "eest": "Europe/Athens",
        "msk": "Europe/Moscow", "ist": "Asia/Kolkata", "india": "Asia/Kolkata", "pkt": "Asia/Karachi",
        "sgt": "Asia/Singapore", "hkt": "Asia/Hong_Kong", "jst": "Asia/Tokyo", "kst": "Asia/Seoul",
        "aest": "Australia/Sydney", "aedt": "Australia/Sydney", "acst": "Australia/Adelaide", "awst": "Australia/Perth",
        "nzst": "Pacific/Auckland", "nzdt": "Pacific/Auckland", "brt": "America/Sao_Paulo", "art": "America/Argentina/Buenos_Aires",
    ]

    /// Places that aren't a time zone's own city name.
    static let places: [String: String] = [
        "la": "America/Los_Angeles", "san francisco": "America/Los_Angeles", "sf": "America/Los_Angeles",
        "seattle": "America/Los_Angeles", "california": "America/Los_Angeles", "nyc": "America/New_York",
        "boston": "America/New_York", "washington": "America/New_York", "dc": "America/New_York", "miami": "America/New_York",
        "atlanta": "America/New_York", "philadelphia": "America/New_York", "texas": "America/Chicago", "austin": "America/Chicago",
        "houston": "America/Chicago", "dallas": "America/Chicago", "colorado": "America/Denver", "hawaii": "Pacific/Honolulu",
        "beijing": "Asia/Shanghai", "china": "Asia/Shanghai", "delhi": "Asia/Kolkata", "new delhi": "Asia/Kolkata",
        "mumbai": "Asia/Kolkata", "bangalore": "Asia/Kolkata", "bengaluru": "Asia/Kolkata", "japan": "Asia/Tokyo",
        "korea": "Asia/Seoul", "england": "Europe/London", "scotland": "Europe/London", "ireland": "Europe/Dublin",
        "france": "Europe/Paris", "germany": "Europe/Berlin", "spain": "Europe/Madrid", "italy": "Europe/Rome",
        "netherlands": "Europe/Amsterdam", "sweden": "Europe/Stockholm", "russia": "Europe/Moscow",
        "australia": "Australia/Sydney", "melbourne": "Australia/Melbourne", "new zealand": "Pacific/Auckland",
        "brazil": "America/Sao_Paulo", "rio": "America/Sao_Paulo", "canada": "America/Toronto", "montreal": "America/Toronto",
        "uae": "Asia/Dubai", "abu dhabi": "Asia/Dubai", "israel": "Asia/Jerusalem", "tel aviv": "Asia/Jerusalem",
        "philippines": "Asia/Manila", "vietnam": "Asia/Ho_Chi_Minh", "hanoi": "Asia/Bangkok", "indonesia": "Asia/Jakarta",
        "nigeria": "Africa/Lagos", "kenya": "Africa/Nairobi", "south africa": "Africa/Johannesburg", "egypt": "Africa/Cairo",
        "mexico": "America/Mexico_City", "argentina": "America/Argentina/Buenos_Aires", "here": "", "local": "",
    ]

    /// A zone for an abbreviation, a place, or a city in a time-zone name ("los angeles", "tokyo").
    static func zone(named raw: String) -> TimeZone? {
        let name = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?.!")))
            .replacingOccurrences(of: "time", with: "").trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= 30 else { return nil }
        if let id = abbreviations[name] ?? places[name] { return id.isEmpty ? .current : TimeZone(identifier: id) }
        if let offset = utcOffset(name) { return offset }
        let key = name.replacingOccurrences(of: " ", with: "_")
        if let id = cityIndex[key] { return TimeZone(identifier: id) }
        return nil
    }

    /// "utc+5", "gmt-3:30".
    private static func utcOffset(_ name: String) -> TimeZone? {
        guard name.hasPrefix("utc") || name.hasPrefix("gmt"), name.count > 3 else { return nil }
        let rest = name.dropFirst(3)
        guard let sign = rest.first, sign == "+" || sign == "-" else { return nil }
        let parts = rest.dropFirst().split(separator: ":")
        guard let hours = parts.first.flatMap({ Int($0) }), hours <= 14 else { return nil }
        let minutes = parts.count > 1 ? Int(parts[1]) ?? 0 : 0
        return TimeZone(secondsFromGMT: (sign == "-" ? -1 : 1) * (hours * 3600 + minutes * 60))
    }

    /// "los_angeles" → "America/Los_Angeles", for every zone macOS knows.
    private static let cityIndex: [String: String] = {
        var index: [String: String] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            guard let city = id.split(separator: "/").last else { continue }
            index[city.lowercased()] = id
        }
        return index
    }()

    static func placeName(_ typed: String, zone: TimeZone) -> String {
        let trimmed = typed.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "?.!")))
        if trimmed.count <= 4 { return trimmed.uppercased() }
        return trimmed.split(separator: " ").map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
    }

    static func clock(_ date: Date, in zone: TimeZone, locale: Locale) -> String {
        var style = Date.FormatStyle(date: .omitted, time: .shortened, locale: locale)
        style.timeZone = zone
        return date.formatted(style)
    }

    /// "the next day", "the day before" when the date changes between the zones.
    static func dayNote(_ date: Date, from source: TimeZone, to target: TimeZone, locale: Locale) -> String? {
        var a = Calendar(identifier: .gregorian), b = Calendar(identifier: .gregorian)
        a.timeZone = source
        b.timeZone = target
        let sourceDay = a.dateComponents([.year, .month, .day], from: date)
        let targetDay = b.dateComponents([.year, .month, .day], from: date)
        guard sourceDay != targetDay, let s = a.date(from: sourceDay), let t = a.date(from: targetDay) else { return nil }
        return t > s ? "the next day" : "the day before"
    }

    static func zoneNote(_ zone: TimeZone, at date: Date) -> String {
        let seconds = zone.secondsFromGMT(for: date)
        let hours = seconds / 3600, minutes = abs(seconds % 3600) / 60
        return minutes == 0 ? "UTC\(hours >= 0 ? "+" : "")\(hours)" : "UTC\(hours >= 0 ? "+" : "")\(hours):\(String(format: "%02d", minutes))"
    }
}
