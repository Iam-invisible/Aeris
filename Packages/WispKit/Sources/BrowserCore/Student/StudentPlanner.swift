import Foundation

/// A binder keeps explicit snapshots of citations and quotes, so a reading can be closed after collecting it.
public struct BinderReading: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var source: CitationSource
    public var quotes: [String]

    /// A heading on a reading still belongs to its tab. Keep queries and hash routes distinct.
    public static func pageURL(_ url: URL?) -> URL? {
        guard let url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false),
              ["http", "https"].contains(parts.scheme?.lowercased()), parts.host != nil else { return nil }
        parts.user = nil
        parts.password = nil
        if let hash = parts.fragment, !hash.hasPrefix("/"), !hash.hasPrefix("!") { parts.fragment = nil }
        return parts.url
    }

    public func matches(_ url: URL?) -> Bool { Self.pageURL(url) == source.url }

    public init(source: CitationSource) {
        id = UUID()
        self.source = source
        quotes = []
    }
}

/// One item on the assignment dashboard. Progress, notes and readings travel together in this Space.
public struct StudentAssignment: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var course: String
    public var due: Date?
    public var percent: Int
    public var notes: String
    public var readings: [BinderReading]

    public init(title: String, course: String = "", due: Date? = nil) {
        id = UUID()
        self.title = title
        self.course = course
        self.due = due
        percent = 0
        notes = ""
        readings = []
    }

    /// Keep URL queries (different papers often share the same path), but never embed credentials.
    public mutating func collect(_ source: CitationSource, quote: String? = nil, refresh: Bool = true) {
        guard let url = BinderReading.pageURL(source.url) else { return }
        var citation = source
        citation.url = url
        if let index = readings.firstIndex(where: { $0.source.url == url }) {
            if refresh { readings[index].source = citation }
        } else {
            readings.append(BinderReading(source: citation))
        }
        guard let index = readings.firstIndex(where: { $0.source.url == url }),
              let text = quote?.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty, !readings[index].quotes.contains(text) else { return }
        readings[index].quotes.append(text)
    }

    public func bibliography(_ style: CitationStyle) -> [CitationText] {
        var seen = Set<String>()
        return readings.compactMap { reading -> CitationText? in
            let source = reading.source
            let key = source.doi?.isEmpty == false ? source.link.lowercased() : source.url.absoluteString
            guard seen.insert(key).inserted else { return nil }
            return CitationFormatter.format(source, style: style)
        }.sorted { $0.plain.localizedCaseInsensitiveCompare($1.plain) == .orderedAscending }
    }

    public static func dashboard(_ items: [Self]) -> [Self] {
        items.sorted {
            if ($0.percent == 100) != ($1.percent == 100) { return $1.percent == 100 }
            return ($0.due ?? .distantFuture) < ($1.due ?? .distantFuture)
        }
    }
}

/// The selected assignment is restored when returning to the desk.
public struct StudentPlanner: Codable, Equatable, Sendable {
    public var assignments: [StudentAssignment] = []
    public var selected: UUID?

    public init() {}

    public mutating func add(_ assignment: StudentAssignment) {
        assignments.append(assignment)
        selected = assignment.id
    }

    public mutating func remove(_ id: UUID) {
        assignments.removeAll { $0.id == id }
        if id == selected { selected = StudentAssignment.dashboard(assignments).first?.id }
    }
}
