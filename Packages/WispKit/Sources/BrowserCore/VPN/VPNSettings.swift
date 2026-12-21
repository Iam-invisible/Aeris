import Foundation

/// When Wisp turns the VPN on by itself, and whether it shows where you connected.
///
/// Why only "turn on": the VPN covers the whole Mac, so Wisp never turns it off behind your back (quitting Wisp or
/// closing a private window leaves it as it is).
public struct VPNSettings: Codable, Equatable, Sendable {
    /// Turn it on when Wisp opens.
    public var connectsOnLaunch = false
    /// Turn it on when you open a private window.
    public var connectsForPrivateWindows = false
    /// A card that shows where you connected (country, city and address) each time it connects.
    public var showsConnectionCard = true

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = VPNSettings()
        connectsOnLaunch = (try? c.decodeIfPresent(Bool.self, forKey: .connectsOnLaunch)) ?? d.connectsOnLaunch
        connectsForPrivateWindows = (try? c.decodeIfPresent(Bool.self, forKey: .connectsForPrivateWindows))
            ?? d.connectsForPrivateWindows
        showsConnectionCard = (try? c.decodeIfPresent(Bool.self, forKey: .showsConnectionCard)) ?? d.showsConnectionCard
    }

    private enum CodingKeys: String, CodingKey { case connectsOnLaunch, connectsForPrivateWindows, showsConnectionCard }
}
