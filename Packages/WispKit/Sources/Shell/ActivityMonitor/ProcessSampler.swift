import BrowserCore
import Darwin
import Foundation

/// Memory and CPU time of Wisp and its own WebKit helper processes, read with Darwin calls. Runs off the
/// main thread (it lists every process on the Mac to find the helpers).
enum ProcessSampler {
    /// One process's footprint and CPU time, or nil if it's gone.
    static func sample(_ pid: pid_t) -> ProcessSample? {
        var info = rusage_info_v2()
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V2, $0)
            }
        }
        guard result == 0 else { return nil }
        let ticks = info.ri_user_time + info.ri_system_time
        return ProcessSample(pid: pid, footprint: info.ri_phys_footprint, cpuNanoseconds: nanoseconds(ticks))
    }

    /// WebKit helpers (pages, networking, graphics) that macOS counts as Wisp's, the way Activity Monitor
    /// groups them. `attributed` is false when macOS can't say whose a helper is; then only `pagePIDs` (the
    /// tabs' own processes) are returned, so other apps' pages are never counted.
    static func helpers(pagePIDs: Set<pid_t>) -> (helpers: [(sample: ProcessSample, kind: WebProcessKind)], attributed: Bool) {
        let own = getpid()
        let responsible = responsiblePIDFunction()
        var result: [(sample: ProcessSample, kind: WebProcessKind)] = []
        for (pid, name) in ProcessMetrics.webKitProcesses() {
            // The web view identifies its own page directly. The responsible process may be a
            // launcher (especially in a test host), so only require attribution for extra helpers.
            guard pagePIDs.contains(pid) || responsible?(pid) == own else { continue }
            guard let sample = sample(pid) else { continue }
            result.append((sample, WebProcessKind.kind(forExecutableName: name)))
        }
        // Some WebKit builds omit page helper paths from the process list.
        let known = Set(result.map { $0.sample.pid })
        for pid in pagePIDs.subtracting(known) where pid != own && pid > 0 {
            if let sample = sample(pid) { result.append((sample, .webContent)) }
        }
        return (result, responsible != nil)
    }

    private typealias ResponsiblePID = @convention(c) (pid_t) -> pid_t

    /// `responsibility_get_pid_responsible_for_pid` from libSystem: not in the public headers, so it's
    /// looked up at run time and skipped if missing (DECISIONS.md "Activity Monitor").
    private static func responsiblePIDFunction() -> ResponsiblePID? {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
        else { return nil }
        return unsafeBitCast(symbol, to: ResponsiblePID.self)
    }

    /// rusage times are in Mach absolute time units (not nanoseconds on Apple silicon).
    private static func nanoseconds(_ ticks: UInt64) -> UInt64 {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        guard timebase.denom > 0 else { return ticks }
        return ticks / UInt64(timebase.denom) * UInt64(timebase.numer)
    }
}
