import Foundation
import Testing
@testable import BrowserCore

@Suite("Activity report")
struct ActivityReportTests {
    private let window = UUID()
    private let mb: UInt64 = 1024 * 1024

    private func tab(_ title: String, pid: Int32?, asleep: Bool = false, id: UUID = UUID()) -> ActivityTab {
        ActivityTab(id: id, windowID: window, title: title, host: "example.com", isPrivate: false,
                    isAsleep: asleep, isAudible: false, pid: pid)
    }

    private func sample(_ pid: Int32, _ megabytes: UInt64, cpu: UInt64 = 0) -> ProcessSample {
        ProcessSample(pid: pid, footprint: megabytes * mb, cpuNanoseconds: cpu)
    }

    @Test func processKinds() {
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.WebContent") == .webContent)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.WebContent.Development") == .webContent)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.WebContent.CaptivePortal") == .webContent)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.Networking") == .networking)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.GPU") == .gpu)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.GPU.Development") == .gpu)
        #expect(WebProcessKind.kind(forExecutableName: "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.Networking.xpc/Contents/MacOS/com.apple.WebKit.Networking") == .networking)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.Model") == .other)
        #expect(WebProcessKind.kind(forExecutableName: "WebContent") == .other)
        #expect(WebProcessKind.kind(forExecutableName: "com.apple.WebKit.WebContentX") == .other)
        #expect(WebProcessKind.kind(forExecutableName: "") == .other)
    }

    @Test func matchesTabsAndBuildsSystemRows() {
        let news = tab("News", pid: 10)
        let mail = tab("Mail", pid: 11)
        let report = ActivityReport.make(
            tabs: [news, mail], app: sample(1, 100),
            helpers: [(sample(10, 50), .webContent), (sample(11, 300), .webContent), (sample(12, 20), .webContent),
                      (sample(13, 25), .webContent), (sample(20, 40), .networking), (sample(30, 60), .gpu),
                      (sample(31, 5), .gpu)],
            previousCPU: [:], elapsed: 1, perTabAvailable: true)
        #expect(report.tabs.map(\.id) == ["tab:\(mail.id.uuidString)", "tab:\(news.id.uuidString)"])
        #expect(report.tabs.map(\.memory) == [300 * mb, 50 * mb])
        #expect(report.tabs.allSatisfy { $0.cpuPercent == nil && $0.sharedWith == 0 })
        #expect(report.system.map(\.id) == ["browser", "networking", "gpu", "other"])
        #expect(report.system.map(\.memory) == [100 * mb, 40 * mb, 65 * mb, 45 * mb])
        #expect(report.system[3].kind == .otherWebContent(count: 2))
        #expect(report.totalMemory == (100 + 50 + 300 + 20 + 25 + 40 + 60 + 5) * mb)
        #expect(report.perTabAvailable)
    }

    @Test func browserRowAlwaysPresentOthersOnlyWhenTheyExist() {
        let report = ActivityReport.make(tabs: [], app: sample(1, 100), helpers: [], previousCPU: [:], elapsed: 1,
                                         perTabAvailable: false)
        #expect(report.system.map(\.id) == ["browser"])
        #expect(report.system[0].kind == .browser)
        #expect(report.system[0].sharedWith == 0)
        #expect(report.tabs.isEmpty)
        #expect(report.totalMemory == 100 * mb)
        #expect(!report.perTabAvailable)
    }

    @Test func otherHelpersCountTowardTheBrowserRow() {
        let report = ActivityReport.make(tabs: [], app: sample(1, 100), helpers: [(sample(40, 7), .other)],
                                         previousCPU: [:], elapsed: 1, perTabAvailable: true)
        #expect(report.system.map(\.id) == ["browser"])
        #expect(report.system[0].memory == 107 * mb)
        #expect(report.totalMemory == 107 * mb)
    }

    @Test func duplicateHelpersCountOnce() {
        let report = ActivityReport.make(tabs: [], app: sample(1, 100),
                                         helpers: [(sample(20, 40), .networking), (sample(20, 40), .networking),
                                                   (sample(1, 100), .other)],
                                         previousCPU: [:], elapsed: 1, perTabAvailable: true)
        #expect(report.totalMemory == 140 * mb)
        #expect(report.system.map(\.memory) == [100 * mb, 40 * mb])
    }

    @Test func sharedProcessesAndAsleepTabs() {
        let a = tab("Alpha", pid: 10)
        let b = tab("Beta", pid: 10)
        let sleeping = tab("Sleeping", pid: 10, asleep: true)
        let unknown = tab("Unknown", pid: nil)
        let gone = tab("Gone", pid: 99)
        let report = ActivityReport.make(tabs: [unknown, sleeping, b, gone, a], app: sample(1, 100),
                                         helpers: [(sample(10, 80, cpu: 2_000_000_000), .webContent)],
                                         previousCPU: [10: 1_000_000_000], elapsed: 2, perTabAvailable: true)
        // Two awake tabs share pid 10; ties sort by title; nil memory rows last, by title.
        #expect(report.tabs.map(\.id) == [a, b, gone, sleeping, unknown].map { "tab:\($0.id.uuidString)" })
        #expect(report.tabs.map(\.memory) == [80 * mb, 80 * mb, nil, nil, nil])
        #expect(report.tabs.map(\.sharedWith) == [1, 1, 0, 0, 0])
        #expect(report.tabs.map(\.cpuPercent) == [50, 50, nil, nil, nil])
        // The process is used by a listed (awake) tab, so there's no "other" row.
        #expect(report.system.map(\.id) == ["browser"])
    }

    @Test func processUsedOnlyByAsleepTabIsOther() {
        let sleeping = tab("Sleeping", pid: 10, asleep: true)
        let report = ActivityReport.make(tabs: [sleeping], app: sample(1, 100), helpers: [(sample(10, 30), .webContent)],
                                         previousCPU: [:], elapsed: 1, perTabAvailable: true)
        #expect(report.tabs[0].memory == nil)
        #expect(report.system.last?.kind == .otherWebContent(count: 1))
    }

    @Test func titleSortIsNatural() {
        let t2 = tab("Tab 2", pid: nil)
        let t10 = tab("Tab 10", pid: nil)
        let report = ActivityReport.make(tabs: [t10, t2], app: sample(1, 1), helpers: [], previousCPU: [:],
                                         elapsed: 1, perTabAvailable: true)
        #expect(report.tabs.map(\.id) == ["tab:\(t2.id.uuidString)", "tab:\(t10.id.uuidString)"])
    }

    @Test func cpuMaths() {
        let app = sample(1, 100, cpu: 5_000_000_000)
        let helpers: [(sample: ProcessSample, kind: WebProcessKind)] = [
            (sample(20, 10, cpu: 3_000_000_000), .networking),
            (sample(21, 10, cpu: 9_000_000_000), .networking),
            (sample(30, 10, cpu: 1_000_000_000), .gpu),
            (sample(40, 10, cpu: 100), .webContent),
        ]
        // App used 1s over 0.5s → 200% (several cores). 20 has no earlier value, 21 used 1s → 200%.
        // GPU counter went backwards → nil. Other: no earlier value → nil.
        let previous: [Int32: UInt64] = [1: 4_000_000_000, 21: 8_000_000_000, 30: 2_000_000_000]
        let report = ActivityReport.make(tabs: [], app: app, helpers: helpers, previousCPU: previous, elapsed: 0.5,
                                         perTabAvailable: true)
        #expect(report.system.map(\.id) == ["browser", "networking", "gpu", "other"])
        #expect(report.system.map(\.cpuPercent) == [200, 200, nil, nil])

        let zero = ActivityReport.make(tabs: [], app: app, helpers: helpers, previousCPU: previous, elapsed: 0,
                                       perTabAvailable: true)
        #expect(zero.system.allSatisfy { $0.cpuPercent == nil })
        let negative = ActivityReport.make(tabs: [], app: app, helpers: helpers, previousCPU: previous, elapsed: -1,
                                           perTabAvailable: true)
        #expect(negative.system.allSatisfy { $0.cpuPercent == nil })
    }

    @Test func cpuTimesForNextSample() {
        let times = ActivityReport.cpuTimes(app: sample(1, 1, cpu: 7),
                                            helpers: [(sample(2, 1, cpu: 8), .webContent), (sample(3, 1, cpu: 9), .gpu)])
        #expect(times == [1: 7, 2: 8, 3: 9])
    }

    @Test func memoryFormat() {
        #expect(ActivityFormat.memory(0) == "0 MB")
        #expect(ActivityFormat.memory(312 * mb) == "312 MB")
        #expect(ActivityFormat.memory(312 * mb + 400 * 1024) == "312 MB")
        #expect(ActivityFormat.memory(1023 * mb) == "1023 MB")
        #expect(ActivityFormat.memory(1024 * mb - 1) == "1.0 GB")
        #expect(ActivityFormat.memory(1024 * mb) == "1.0 GB")
        #expect(ActivityFormat.memory(1229 * mb) == "1.2 GB")
        #expect(ActivityFormat.memory(10 * 1024 * mb) == "10.0 GB")
    }

    @Test func cpuFormat() {
        #expect(ActivityFormat.cpu(0) == "0%")
        #expect(ActivityFormat.cpu(0.09) == "0%")
        #expect(ActivityFormat.cpu(-3) == "0%")
        #expect(ActivityFormat.cpu(.nan) == "0%")
        #expect(ActivityFormat.cpu(0.1) == "0.1%")
        #expect(ActivityFormat.cpu(3.24) == "3.2%")
        #expect(ActivityFormat.cpu(9.99) == "10%")
        #expect(ActivityFormat.cpu(45.4) == "45%")
        #expect(ActivityFormat.cpu(245.6) == "246%")
    }
}
