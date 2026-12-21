import Foundation

/// A VPN app Wisp can turn on and off. Only Proton VPN for now.
///
/// Why through the app: Proton VPN has no public API for browsers. Its Mac app saves a VPN profile in macOS
/// (System Settings ▸ VPN), and macOS lets any app start or stop that profile. So Wisp works with the app the
/// user already trusts and signs in to, and never sees their account, keys or servers.
public struct VPNProvider: Sendable, Equatable {
    public let name: String
    /// The app's bundle ID, which is also the profile's provider ID in macOS's network settings.
    public let appBundleID: String
    /// Where to get the app.
    public let downloadURL: URL

    public static let proton = VPNProvider(name: "Proton VPN", appBundleID: "ch.protonvpn.mac",
                                           downloadURL: URL(string: "https://protonvpn.com/download")!)
}

/// A VPN profile in macOS's network settings (what `scutil --nc list` shows).
public struct VPNService: Sendable, Equatable, Identifiable {
    /// The network service ID (a UUID string), used to start and stop it.
    public let id: String
    public let name: String
    /// The app that made it (the interface's subtype), e.g. "ch.protonvpn.mac".
    public let providerID: String?
    public let isEnabled: Bool

    public init(id: String, name: String, providerID: String?, isEnabled: Bool = true) {
        self.id = id
        self.name = name
        self.providerID = providerID
        self.isEnabled = isEnabled
    }

    /// The provider's profile among `services`: one it made (matched by bundle ID, or by name for profiles without
    /// one), enabled ones first, keeping macOS's order otherwise.
    public static func profile(for provider: VPNProvider, in services: [VPNService]) -> VPNService? {
        let compactName = provider.name.replacingOccurrences(of: " ", with: "").lowercased()
        let matches = services.filter { service in
            if let providerID = service.providerID, !providerID.isEmpty {
                return providerID == provider.appBundleID || providerID.hasPrefix(provider.appBundleID + ".")
            }
            return service.name.replacingOccurrences(of: " ", with: "").lowercased().hasPrefix(compactName)
        }
        return matches.first(where: \.isEnabled) ?? matches.first
    }
}
