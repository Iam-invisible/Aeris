import Foundation

/// A session-only trend. Keep aggregate counts, never a title, URL, process ID or browsing log.
public struct PerformanceHistory: Sendable {
    /// One observation of the whole browser, including shared helpers only once.
    public struct Sample: Sendable, Equatable {
        public let date: Date
        public let bytes: UInt64
        public let sleeping: Int
        public let background: Int

        public init(date: Date, bytes: UInt64, sleeping: Int, background: Int) {
            self.date = date
            self.bytes = bytes
            self.sleeping = sleeping
            self.background = background
        }
    }

    public private(set) var samples: [Sample] = []
    public init() {}

    public mutating func record(_ sample: Sample) {
        if let last = samples.last {
            guard sample.date >= last.date else { return }
            if sample.date.timeIntervalSince(last.date) < 1 { samples.removeLast() }
        }
        samples.append(sample)
        if samples.count > 120 { samples.removeFirst(samples.count - 120) }
    }
}

/// A short average of CPU use is an energy indicator, not a measurement of power draw.
public struct TabImpact: Sendable {
    /// CPU usage as a fraction of one core, in percent. Wait for three readings to suppress brief load spikes.
    public enum Level: String, Sendable {
        case low = "Low", moderate = "Medium", high = "High"
    }
    private var readings: [Int32: [Double]] = [:]
    public init() {}

    public mutating func record(_ rows: [ActivityRow]) {
        var next: [Int32: [Double]] = [:]
        for row in rows {
            guard case .tab(let tab) = row.kind, !tab.isAsleep, let pid = tab.pid,
                  let cpu = row.cpuPercent, cpu.isFinite, cpu >= 0, next[pid] == nil else { continue }
            next[pid] = Array(((readings[pid] ?? []) + [cpu]).suffix(3))
        }
        readings = next
    }

    public func level(for pid: Int32) -> Level? {
        guard let values = readings[pid], values.count == 3 else { return nil }
        let average = values.reduce(0, +) / 3
        return average >= 20 ? .high : average >= 5 ? .moderate : .low
    }
}
