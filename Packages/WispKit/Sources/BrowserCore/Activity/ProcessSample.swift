import Foundation

/// One reading of a process's memory and CPU time. The app gathers these (with `proc_pid_rusage`) and hands
/// them to `ActivityReport`, which keeps the matching and maths testable without real processes.
public struct ProcessSample: Equatable, Sendable {
    public var pid: Int32
    /// Physical memory footprint in bytes, the number Activity Monitor shows as "Memory".
    public var footprint: UInt64
    /// Total CPU time used so far (user + system), in nanoseconds.
    public var cpuNanoseconds: UInt64

    public init(pid: Int32, footprint: UInt64, cpuNanoseconds: UInt64) {
        self.pid = pid
        self.footprint = footprint
        self.cpuNanoseconds = cpuNanoseconds
    }
}

/// Which WebKit helper a process is. WebKit runs pages, networking and graphics in separate helper
/// processes, and the Activity Monitor window lists each kind differently.
public enum WebProcessKind: String, Sendable {
    case webContent, networking, gpu, other

    private static let prefix = "com.apple.WebKit."

    /// From an executable name like "com.apple.WebKit.WebContent", "com.apple.WebKit.Networking", "com.apple.WebKit.GPU" (also accept names with suffixes such as ".Development" or "WebContent.CaptivePortal"; match on the component after "com.apple.WebKit.").
    public static func kind(forExecutableName name: String) -> WebProcessKind {
        // Accept a full path too ("…/MacOS/com.apple.WebKit.WebContent").
        let executable = name.split(separator: "/").last.map(String.init) ?? name
        guard let range = executable.range(of: prefix, options: [.caseInsensitive, .anchored]) else { return .other }
        let component = executable[range.upperBound...].prefix { $0 != "." }.lowercased()
        switch component {
        case "webcontent": return .webContent
        case "networking": return .networking
        case "gpu": return .gpu
        default: return .other
        }
    }
}
