import Foundation

/// What the VPN switch was asked to do, and what to tell macOS so it ends up there.
///
/// Why: macOS can only start a VPN that's off and stop one that's on or connecting. A tap while it's turning off used
/// to be dropped (the switch snapped back), and between a tap and macOS's first report the switch and shield showed
/// the old state. This keeps the request until macOS gets there: a start asked for while it's turning off is sent the
/// moment it's off, and the switch shows what was asked from the tap on.
public struct VPNSwitch: Sendable, Equatable {
    public enum Command: Sendable, Equatable { case start, stop }

    enum Pending: Sendable, Equatable {
        /// Asked to turn on while it was turning off: start once it's off.
        case startWhenOff
        /// Started; waiting for macOS to say it's connecting.
        case starting
        /// Stopped; waiting for macOS to say it's turning off.
        case stopping
    }

    private(set) var pending: Pending?

    public init() {}

    /// Whether a request is still on its way.
    public var isWaiting: Bool { pending != nil }

    /// The user (or Wisp, at launch or for a private window) asks for on or off while macOS says `status`. Returns
    /// what to tell macOS now, or nil when there's nothing to send yet (or at all).
    public mutating func ask(on: Bool, status: VPNStatus) -> Command? {
        switch (on, status) {
        case (true, .off):
            pending = .starting
            return .start
        case (true, .disconnecting):
            pending = .startWhenOff
            return nil
        case (true, _):
            pending = nil
            return nil
        case (false, .on), (false, .connecting):
            pending = .stopping
            return .stop
        case (false, _):
            // Off, or already turning off (which also drops a start that was waiting for it).
            pending = nil
            return nil
        }
    }

    /// macOS reports `status`. Returns a command that's now due (the waiting start, once it's off).
    public mutating func statusChanged(to status: VPNStatus) -> Command? {
        switch (pending, status) {
        case (.startWhenOff?, .off):
            pending = .starting
            return .start
        case (.startWhenOff?, .connecting), (.startWhenOff?, .on):
            pending = nil
        case (.starting?, .connecting), (.starting?, .on), (.starting?, .off):
            // Connecting, or it didn't start (an "off" after the start reaches here only once macOS has answered).
            pending = nil
        case (.stopping?, .disconnecting), (.stopping?, .off), (.stopping?, .on):
            pending = nil
        default:
            break
        }
        return nil
    }

    /// macOS turned the command down (start or stop returned false): stop waiting.
    public mutating func failed() { pending = nil }

    /// What to show for macOS's `status`, with the request on its way taken into account, so a tap shows at once.
    public func shown(_ status: VPNStatus) -> VPNStatus {
        switch (pending, status) {
        case (.starting?, .off), (.startWhenOff?, .off), (.startWhenOff?, .disconnecting): .connecting
        case (.stopping?, .on), (.stopping?, .connecting): .disconnecting
        default: status
        }
    }
}
