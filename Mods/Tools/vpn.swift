import SwiftUI
import WebKit
import SystemConfiguration

struct Tool: View {
    let page: WKWebView?
    let directory: URL
    @State private var status = "Choose your location in Proton VPN."
    var body: some View {
        VStack(spacing: 14) {
            Text(status)
            Button("Open Proton VPN") {
                if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "ch.protonvpn.mac") {
                    NSWorkspace.shared.open(app)
                } else { status = "Install Proton VPN first." }
            }
            Button("Connect") { change(true) }
            Button("Disconnect") { change(false) }
        }
    }
    private func change(_ start: Bool) {
        guard let prefs = SCPreferencesCreate(nil, "Aeris" as CFString, nil),
              let services = SCNetworkServiceCopyAll(prefs) as? [SCNetworkService],
              let service = services.first(where: { (SCNetworkServiceGetName($0) as String?)?.localizedCaseInsensitiveContains("Proton") == true }),
              let id = SCNetworkServiceGetServiceID(service),
              let connection = SCNetworkConnectionCreateWithServiceID(nil, id, nil, nil) else {
            status = "Set up the Proton VPN profile first."
            return
        }
        let accepted = start ? SCNetworkConnectionStart(connection, nil, true) : SCNetworkConnectionStop(connection, true)
        status = accepted ? "Request sent. Check the connection in Proton VPN." : "Open Proton VPN to change the connection."
    }
}
