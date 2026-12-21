import Foundation

/// Where a system VPN connection is, as macOS reports it.
///
/// Why our own type: BrowserCore can't import SystemConfiguration, and the Shell's raw status number needs one
/// tested place that turns it into words.
public enum VPNStatus: String, Sendable, Equatable {
    case off, connecting, on, disconnecting

    /// From `SCNetworkConnectionStatus`'s raw value: -1 invalid, 0 disconnected, 1 connecting, 2 connected,
    /// 3 disconnecting. Anything unknown reads as off.
    public init(systemStatus: Int) {
        switch systemStatus {
        case 1: self = .connecting
        case 2: self = .on
        case 3: self = .disconnecting
        default: self = .off
        }
    }

    /// On or on its way there: what the switch shows.
    public var isOnOrStarting: Bool { self == .on || self == .connecting }
}
