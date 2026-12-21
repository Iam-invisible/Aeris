import Foundation

/// What Wisp shows about the VPN: whether the app is there, whether it has made its profile yet, and the
/// profile's status. Holds all the wording so the Tools menu row, Settings and the address pill agree.
public enum VPNState: Equatable, Sendable {
    /// The app isn't on this Mac.
    case notInstalled
    /// The app is here but hasn't saved a VPN profile yet (never signed in or never connected).
    case needsSetup
    case status(VPNStatus)

    public static func make(appInstalled: Bool, hasProfile: Bool, status: VPNStatus) -> VPNState {
        if hasProfile { return .status(status) }
        return appInstalled ? .needsSetup : .notInstalled
    }

    public var status: VPNStatus? {
        if case .status(let status) = self { return status }
        return nil
    }

    /// The switch can turn it on or off right here.
    public var canSwitch: Bool { status != nil }
    public var isOnOrStarting: Bool { status?.isOnOrStarting ?? false }

    /// The color the VPN button and rows show: green on, red off, amber while it changes, gray before it's set up.
    public var indicator: VPNIndicator {
        switch status {
        case .on: .on
        case .off: .off
        case .connecting, .disconnecting: .changing
        case nil: .unavailable
        }
    }

    /// A short line under the name, e.g. "On · covers your whole Mac".
    public func detail(for provider: VPNProvider) -> String {
        switch self {
        case .notInstalled: "\(Brand.name) can install \(provider.name) for you"
        case .needsSetup: "Sign in once, then switch it from here"
        case .status(.off): "Off · sites see your location"
        case .status(.connecting): "Connecting…"
        case .status(.on): "On · covers your whole Mac"
        case .status(.disconnecting): "Turning off…"
        }
    }

    /// The button for when the switch can't help yet; nil when it can.
    public func setupTitle(for provider: VPNProvider) -> String? {
        switch self {
        case .notInstalled: "Install"
        case .needsSetup: "Sign in"
        case .status: nil
        }
    }

    /// What the VPN button says when you point at it.
    public func help(for provider: VPNProvider) -> String {
        switch self {
        case .notInstalled: "\(provider.name) isn't installed yet"
        case .needsSetup: "Sign in to \(provider.name) once to use it here"
        case .status(.on): "\(provider.name) is on"
        case .status(.off): "\(provider.name) is off"
        case .status(.connecting): "\(provider.name) is connecting"
        case .status(.disconnecting): "\(provider.name) is turning off"
        }
    }
}

/// The VPN's status as a color: what the button's shield and the rows' dots show.
public enum VPNIndicator: Sendable, Equatable {
    case on, off, changing, unavailable
}

/// Notices whether a VPN that was asked to stop came straight back.
///
/// Why: when Proton VPN connects from its own app it can save its profile "on demand" (and its kill switch does the
/// same), so macOS reconnects the moment anything else stops it. Wisp can't change that setting in another app, so
/// it says why the VPN is still on instead of pretending it's off.
public struct VPNStopWatch: Sendable, Equatable {
    /// How long after asking to stop a reconnect still counts as "came back by itself".
    public static let window: TimeInterval = 8
    public private(set) var stoppedAt: Date?

    public init() {}

    public mutating func didAskToStop(at date: Date) { stoppedAt = date }
    public mutating func reset() { stoppedAt = nil }

    /// True (once) when `status` shows it reconnecting soon after it was asked to stop.
    public mutating func cameBack(_ status: VPNStatus, at date: Date) -> Bool {
        guard let stoppedAt else { return false }
        guard date.timeIntervalSince(stoppedAt) <= Self.window else {
            self.stoppedAt = nil
            return false
        }
        guard status.isOnOrStarting else { return false }
        self.stoppedAt = nil
        return true
    }
}
